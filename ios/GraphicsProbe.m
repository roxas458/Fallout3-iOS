#import "GraphicsProbe.h"
#include "sm2msl.h"
#include <stdlib.h>
static const NSUInteger probeSide=8, probeStride=256;

// vs_3_0: declare POSITION/TEXCOORD0 inputs and outputs, move both through.
static const uint32_t vsTokens[] = {
    0xfffe0300,
    0x0200001f, 0x80000000, 0x900f0000,
    0x0200001f, 0x80000005, 0x900f0001,
    0x0200001f, 0x80000000, 0xe00f0000,
    0x0200001f, 0x80000005, 0xe00f0001,
    0x02000001, 0xe00f0000, 0x90e40000,
    0x02000001, 0xe00f0001, 0x90e40001,
    0x0000ffff
};
// ps_3_0: sample a 2D texture and return its color.
static const uint32_t psTokens[] = {
    0xffff0300,
    0x0200001f, 0x80000005, 0x900f0000,
    0x0200001f, 0x90000000, 0xa00f0800,
    0x03000042, 0x800f0000, 0x90e40000, 0xa0e40800,
    0x02000001, 0x800f0800, 0x80e40000,
    0x0000ffff
};

typedef struct { float position[4], uv[4]; } ProbeVertex;
typedef struct { float halfpixel[4], clip[6][4]; } ProbeVSys;
typedef struct {
    uint32_t alphaFunc; float alphaRef; uint32_t fogMode, fogEnable;
    float fogColor[4], fogParams[4]; uint32_t fogTable, pad[3];
    float lodBias[4][4];
} ProbePSys;
_Static_assert(sizeof(ProbeVSys) == 112, "VSys ABI");
_Static_assert(sizeof(ProbePSys) == 128, "PSys ABI");

static id<MTLLibrary> translatedLibrary(id<MTLDevice> device, const uint32_t *tokens, size_t count,
                                        SMInfo *info, NSString **error) {
    char message[512] = {0};
    char *source = sm_translate(tokens, count, info, NULL, 0, message, sizeof message);
    if (!source) {
        if (error) *error = [NSString stringWithFormat:@"D3D9 translation: %s", message];
        return nil;
    }
    NSString *msl = [NSString stringWithUTF8String:source];
    free(source);
    if (!msl) { if (error) *error = @"Invalid translated MSL"; return nil; }
    MTLCompileOptions *options = [MTLCompileOptions new];
    options.fastMathEnabled = NO;
    NSError *compilerError = nil;
    id<MTLLibrary> lib = [device newLibraryWithSource:msl options:options error:&compilerError];
    if (!lib && error) *error = compilerError.localizedDescription ?: @"Metal shader compilation failed";
    return lib;
}

@interface FO3GraphicsProbe ()
@property(nonatomic,strong) id<MTLDevice> device;
@property(nonatomic,strong) id<MTLCommandQueue> queue;
@property(nonatomic,strong) id<MTLRenderPipelineState> pipeline;
@property(nonatomic,strong) id<MTLBuffer> vertices;
@property(nonatomic,strong) id<MTLBuffer> indices;
@property(nonatomic,strong) id<MTLTexture> texture;
@property(nonatomic,strong) id<MTLSamplerState> sampler;
@property(nonatomic,assign) BOOL busy;
@property(nonatomic,strong) id<MTLTexture> testTarget;
@property(nonatomic,strong) id<MTLBuffer> testReadback;
@end

@implementation FO3GraphicsProbe
- (instancetype)initWithDevice:(id<MTLDevice>)device error:(NSString **)error {
    if (!(self = [super init])) return nil;
    if (!device) { if (error) *error = @"No Metal device"; return nil; }
    self.device = device;
    self.queue = [device newCommandQueue];
    SMInfo vi = {0}, pi = {0};
    id<MTLLibrary> vl = translatedLibrary(device, vsTokens, sizeof vsTokens / sizeof *vsTokens, &vi, error);
    if (!vl) return nil;
    id<MTLLibrary> pl = translatedLibrary(device, psTokens, sizeof psTokens / sizeof *psTokens, &pi, error);
    if (!pl) return nil;
    if (vi.is_ps || !pi.is_ps || vi.in_usage[0] != SEM_POSITION ||
        vi.in_usage[1] != SEM_TEXCOORD || pi.n_color_out != 1 || !(pi.samplers & 1u)) {
        if (error) *error = @"Unexpected shader reflection"; return nil;
    }
    MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
    for (NSUInteger i = 0; i < 2; ++i) {
        vd.attributes[i].format = MTLVertexFormatFloat4;
        vd.attributes[i].offset = i * 4 * sizeof(float);
        vd.attributes[i].bufferIndex = 0;
    }
    vd.layouts[0].stride = sizeof(ProbeVertex);
    vd.layouts[0].stepFunction = MTLVertexStepFunctionPerVertex;
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [vl newFunctionWithName:@"vmain"];
    pd.fragmentFunction = [pl newFunctionWithName:@"pmain"];
    pd.vertexDescriptor = vd;
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    if (!pd.vertexFunction || !pd.fragmentFunction) {
        if (error) *error = @"Translated shader entry point missing"; return nil;
    }
    NSError *pipelineError = nil;
    self.pipeline = [device newRenderPipelineStateWithDescriptor:pd error:&pipelineError];
    if (!self.pipeline) { if (error) *error = pipelineError.localizedDescription ?: @"Pipeline creation failed"; return nil; }

    const ProbeVertex vertices[] = {
        {{-1,-1,0.5,1},{0,1,0,1}},
        {{ 3,-1,0.5,1},{2,1,0,1}},
        {{-1, 3,0.5,1},{0,-1,0,1}}
    };
    const uint16_t indices[] = {0,1,2};
    self.vertices = [device newBufferWithBytes:vertices length:sizeof vertices options:MTLResourceStorageModeShared];
    self.indices = [device newBufferWithBytes:indices length:sizeof indices options:MTLResourceStorageModeShared];
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:2 height:2 mipmapped:NO];
    td.storageMode = MTLStorageModeShared;
    td.usage = MTLTextureUsageShaderRead;
    self.texture = [device newTextureWithDescriptor:td];
    MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
    sd.minFilter = MTLSamplerMinMagFilterNearest; sd.magFilter = MTLSamplerMinMagFilterNearest;
    sd.sAddressMode = MTLSamplerAddressModeClampToEdge; sd.tAddressMode = MTLSamplerAddressModeClampToEdge;
    self.sampler = [device newSamplerStateWithDescriptor:sd];
    if (!self.queue || !self.vertices || !self.indices || !self.texture || !self.sampler) {
        if (error) *error = @"Metal resource allocation failed"; return nil;
    }
    // Known RGBA input, non-symmetric channels detect format swaps.
    const uint8_t rgba[] = {32,192,64,255,32,192,64,255,32,192,64,255,32,192,64,255};
    [self.texture replaceRegion:MTLRegionMake2D(0,0,2,2) mipmapLevel:0 withBytes:rgba bytesPerRow:8];
    return self;
}

- (BOOL)encodeTarget:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer {
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,1);
    id<MTLRenderCommandEncoder> enc = [buffer renderCommandEncoderWithDescriptor:pass];
    if (!enc) return NO;
    [enc setRenderPipelineState:self.pipeline];
    [enc setVertexBuffer:self.vertices offset:0 atIndex:0];
    const float fc[4] = {0}; const int32_t ic[4] = {0}; const uint32_t bc[4] = {0};
    const ProbeVSys vs = {0}; const ProbePSys ps = {.alphaFunc = 8};
    [enc setVertexBytes:fc length:sizeof fc atIndex:20];
    [enc setVertexBytes:ic length:sizeof ic atIndex:21];
    [enc setVertexBytes:bc length:sizeof bc atIndex:22];
    [enc setVertexBytes:&vs length:sizeof vs atIndex:23];
    [enc setFragmentBytes:fc length:sizeof fc atIndex:0];
    [enc setFragmentBytes:ic length:sizeof ic atIndex:1];
    [enc setFragmentBytes:bc length:sizeof bc atIndex:2];
    [enc setFragmentBytes:&ps length:sizeof ps atIndex:3];
    [enc setFragmentTexture:self.texture atIndex:0];
    [enc setFragmentSamplerState:self.sampler atIndex:0];
    [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:3 indexType:MTLIndexTypeUInt16 indexBuffer:self.indices indexBufferOffset:0];
    [enc endEncoding];
    return YES;
}

- (void)renderDrawable:(id<CAMetalDrawable>)drawable completion:(void (^)(NSString *))completion {
    // All entry points and busy state are owned by the UI thread.
    if (self.busy || !drawable) { if (completion) completion(@"Metal frame skipped"); return; }
    self.busy = YES;
    const NSUInteger side = probeSide, stride = probeStride;
    if (!self.testTarget) {
        MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:side height:side mipmapped:NO];
        td.storageMode = MTLStorageModePrivate;
        td.usage = MTLTextureUsageRenderTarget;
        self.testTarget = [self.device newTextureWithDescriptor:td];
    }
    if (!self.testReadback) self.testReadback = [self.device newBufferWithLength:side * stride options:MTLResourceStorageModeShared];
    id<MTLTexture> target = self.testTarget;
    id<MTLBuffer> readback = self.testReadback;
    id<MTLCommandBuffer> buffer = [self.queue commandBuffer];
    if (!target || !readback || !buffer || ![self encodeTarget:target buffer:buffer] ||
        ![self encodeTarget:drawable.texture buffer:buffer]) {
        self.busy = NO; completion(@"Metal render setup failed"); return;
    }
    id<MTLBlitCommandEncoder> blit = [buffer blitCommandEncoder];
    if (!blit) { self.busy = NO; completion(@"Metal readback setup failed"); return; }
    [blit copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
               sourceSize:MTLSizeMake(side,side,1) toBuffer:readback destinationOffset:0
       destinationBytesPerRow:stride destinationBytesPerImage:side*stride];
    [blit endEncoding];
    [buffer presentDrawable:drawable];
    [buffer addCompletedHandler:^(id<MTLCommandBuffer> cmd) {
        NSString *status;
        if (cmd.status != MTLCommandBufferStatusCompleted) {
            status = cmd.error.localizedDescription ?: @"GPU execution failed";
        } else {
            const uint8_t *pixel = (const uint8_t *)readback.contents + 4*stride + 4*4;
            BOOL match = pixel[0] == 64 && pixel[1] == 192 && pixel[2] == 32 && pixel[3] == 255;
            status = match ? @"D3D9 shader + indexed texture draw + GPU readback passed" :
                [NSString stringWithFormat:@"Pixel mismatch BGRA: %u,%u,%u,%u", pixel[0], pixel[1], pixel[2], pixel[3]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ self.busy = NO; completion(status); });
    }];
    [buffer commit];
}
@end
