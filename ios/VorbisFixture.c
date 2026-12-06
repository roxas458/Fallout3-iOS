// Original generated samples; verifies the pinned native libraries without game assets.
#include <vorbis/vorbisenc.h>
#include <vorbis/vorbisfile.h>
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
#include <unistd.h>
int main(void){
    char path[]="/tmp/fo3-vorbis-XXXXXX";
    int fd=mkstemp(path);if(fd<0)return 2;
    FILE *file=fdopen(fd,"wb");if(!file){close(fd);unlink(path);return 2;}
    vorbis_info info;vorbis_info_init(&info);
    if(vorbis_encode_init_vbr(&info,1,48000,0.3f)){fclose(file);unlink(path);vorbis_info_clear(&info);return 2;}
    vorbis_comment vc;vorbis_comment_init(&vc);
    vorbis_dsp_state dsp;vorbis_block block;ogg_stream_state os;
    vorbis_analysis_init(&dsp,&info);vorbis_block_init(&dsp,&block);ogg_stream_init(&os,42);
    ogg_packet a,b,c;ogg_page page;
    vorbis_analysis_headerout(&dsp,&vc,&a,&b,&c);
    ogg_stream_packetin(&os,&a);ogg_stream_packetin(&os,&b);ogg_stream_packetin(&os,&c);
    int ok=1;
#define WRITE_PAGE() do{if(fwrite(page.header,1,page.header_len,file)!=(size_t)page.header_len||fwrite(page.body,1,page.body_len,file)!=(size_t)page.body_len)ok=0;}while(0)
    while(ogg_stream_flush(&os,&page))WRITE_PAGE();
    float **pcm=vorbis_analysis_buffer(&dsp,4800);
    for(int i=0;i<4800;i++)pcm[0][i]=0.15f*sinf((float)i*0.057595865f);
    vorbis_analysis_wrote(&dsp,4800);vorbis_analysis_wrote(&dsp,0);
    while(vorbis_analysis_blockout(&dsp,&block)==1){
        vorbis_analysis(&block,NULL);vorbis_bitrate_addblock(&block);
        while(vorbis_bitrate_flushpacket(&dsp,&a)){
            ogg_stream_packetin(&os,&a);while(ogg_stream_pageout(&os,&page))WRITE_PAGE();
        }
    }
    while(ogg_stream_flush(&os,&page))WRITE_PAGE();
#undef WRITE_PAGE
    if(fclose(file))ok=0;
    ogg_stream_clear(&os);vorbis_block_clear(&block);vorbis_dsp_clear(&dsp);vorbis_comment_clear(&vc);vorbis_info_clear(&info);
    OggVorbis_File vf;
    if(!ok||ov_fopen(path,&vf)){unlink(path);return 1;}
    vorbis_info *vi=ov_info(&vf,-1);
    int meta=vi&&vi->channels==1&&vi->rate==48000&&ov_pcm_total(&vf,-1)==4800;
    char bytes[2048];long n;int stream=0;long total=0;int audible=0;
    while((n=ov_read(&vf,bytes,sizeof bytes,0,2,1,&stream))>0){
        total+=n;for(long i=0;i<n;i++)if(bytes[i])audible=1;
    }
    ov_clear(&vf);unlink(path);
    if(!meta||n<0||total!=9600||!audible)return 1;
    printf("Vorbis codec fixture: encoded/decoded 4800 mono frames at 48000 Hz\n");return 0;
}
