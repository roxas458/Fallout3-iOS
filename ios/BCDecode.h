#pragma once
#include <stddef.h>
#include <stdint.h>
// BC1/2/3/4/5 to RGBA8; caller owns source and destination.
// DXT2/4 use the same stored premultiplied samples as DXT3/5.
unsigned fo3_bc_block_bytes(uint32_t format);
int fo3_bc_decode(uint32_t format,const uint8_t *src,size_t src_size,size_t pitch,
                  uint32_t width,uint32_t height,uint8_t *dst,size_t dst_size);
