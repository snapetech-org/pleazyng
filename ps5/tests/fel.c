// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/native_video.hpp"
#include <assert.h>
#include <stdio.h>
#include <libswscale/swscale.h>

extern void test_arm(void);
extern plz_dv_stream *test_channel(void);
extern void test_present(int64_t pts);
extern void test_complete(int valid);
static AVFrame *rectangle(int width,int height,int level){
    AVFrame *a=av_frame_alloc();
    a->format=AV_PIX_FMT_YUV420P10LE;
    a->width=width;a->height=height;
    assert(av_frame_get_buffer(a,32)>=0);
    for(int c=0;c<3;c++)for(int y=0;y<(height>>!!c);y++)
        for(int x=0;x<(width>>!!c);x++)plz_row(a,c,y)[x]=level;
    return a;
}
static AVFrame *picture(int width,int level){return rectangle(width,width,level);}
// Compare every 10-bit and 12-bit code with the scalar reference, including
// the final four columns, mixed MMR orders and both enhancement layer sizes.
static void check_dual(AVDOVIMetadata *md,int scale,int order){
    enum { width=236, pixels=width*width };
    AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    for(int c=1;c<3;c++){
        AVDOVIReshapingCurve *cv=m->curves+c;
        cv->mmr_order[0]=c==1?order:4-order;
        for(int j=0;j<3;j++)for(int k=0;k<7;k++)
            cv->mmr_coef[0][j][k]=(j==0 && k==c?1<<20:0)+((k*179+j*727+c*31)%3001)-1500;
    }
    plz_curve tables[3];
    assert(plz_fel_tables(md,tables));
    AVFrame *b=picture(width,0),*e=picture(width/scale,0);
    for(int c=0;c<3;c++)for(int y=0;y<(width>>!!c);y++)for(int x=0;x<(width>>!!c);x++){
        plz_row(b,c,y)[x]=(x*19+y*23+37*c+x*y)&1023;
        if(x<(e->width>>!!c) && y<(e->height>>!!c))
            plz_row(e,c,y)[x]=(x*43+y*79+101*c)&1023;
    }
    AVFrame *ref=av_frame_clone(b);
    assert(ref && av_frame_make_writable(ref)==0);
    uint16_t *actual=av_malloc(pixels*3),*expected=av_malloc(pixels*3);
    assert(actual && expected);
    plz_job scalar={ref,e,tables,0,expected},vector={b,e,tables,1,actual};
    plz_rows(&scalar,0,0,1,1);
    for(int job=0;job<7;job++)plz_rows(&vector,job,0,7,1);
    assert(!memcmp(actual,expected,pixels*3));
    for(int c=0;c<3;c++)for(int y=0;y<(width>>!!c);y++)
        assert(!memcmp(plz_row(b,c,y),plz_row(ref,c,y),2*(width>>!!c)));
    av_free(actual);av_free(expected);
    av_frame_free(&b);av_frame_free(&ref);av_frame_free(&e);
}
int main(int argc,char **argv){
    // Odd SIMD tails, both chroma planes and edge replication. Check against
    // the old full-frame scaler on a non-uniform 10-bit enhancement layer.
    AVFrame *small=picture(118,0),*large=picture(236,0);
    for(int c=0;c<3;c++)for(int y=0;y<(118>>!!c);y++)for(int x=0;x<(118>>!!c);x++)
        plz_row(small,c,y)[x]=(x*7+y*197+x*y*9+13*c)&1023;
    struct SwsContext *ref=sws_getContext(118,118,small->format,236,236,large->format,SWS_BILINEAR,NULL,NULL,NULL);
    assert(ref && sws_scale(ref,(const uint8_t*const*)small->data,small->linesize,
        0,118,large->data,large->linesize)==236);
    for(int c=0;c<3;c++)for(int y=0;y<(236>>!!c);y++){
        uint16_t line[236];
        plz_expand(line,small,c,y);
        assert(!memcmp(line,plz_row(large,c,y),sizeof(uint16_t)*(236>>!!c)));
    }
    sws_freeContext(ref);av_frame_free(&small);av_frame_free(&large);
    assert(argc==2);
    FILE *file=fopen(argv[1],"rb");assert(file);
    uint8_t data[65536],wrapped[131072];
    int len=fread(data,1,sizeof data,file);fclose(file);
    assert(len>8 && len<sizeof data);
    plz_fel f={.enabled=1,.length_bytes=4};
    int used=0;
    for(int i=plz_start(data,len,0);i<len;){
        int first=i+3;
        i=plz_start(data,len,first);
        int n=i-first+2;
        wrapped[used++]=0;wrapped[used++]=0;
        wrapped[used++]=n>>8;wrapped[used++]=n;
        wrapped[used++]=126;wrapped[used++]=1;
        memcpy(wrapped+used,data+first,n-2);used+=n-2;
    }
    assert(!plz_el_packet(wrapped,used-1,4));
    uint8_t annex[]={0,0,0,1,126,1,64,1,16};
    AVPacket *el=plz_el_packet(annex,sizeof annex,0);
    assert(el && el->size==7 && el->data[4]==64);av_packet_free(&el);
    AVPacket p={.data=wrapped,.size=used,.pts=41708,.dts=41708};
    plz_fel_feed(&f,&p);plz_fel_feed(&f,NULL);
    assert(!plz_fel_take(&f,41707));
    AVFrame *e=plz_fel_take(&f,41708);
    assert(e && e->width==64 && !plz_fel_take(&f,41708));
    av_frame_free(&e);
    plz_fel_reset(&f,0);
    plz_fel_feed(&f,&p);plz_fel_feed(&f,NULL);
    assert(f.count==1);plz_fel_reset(&f,0);assert(!f.count);
    AVFrame *b=picture(128,512);e=picture(64,514);
    AVDOVIMetadata *md=av_dovi_metadata_alloc(NULL);
    AVDOVIRpuDataHeader *h=av_dovi_get_header(md);
    h->bl_bit_depth=h->el_bit_depth=10;h->coef_log2_denom=20;
    AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    m->nlq_method_idc=AV_DOVI_NLQ_LINEAR_DZ;
    for(int c=0;c<3;c++){
        AVDOVIReshapingCurve *cv=m->curves+c;
        cv->num_pivots=2;cv->pivots[1]=1023;cv->poly_order[0]=1;
        cv->mapping_idc[0]=AV_DOVI_MAPPING_POLYNOMIAL;
        cv->poly_coef[0][1]=1<<20;
        m->nlq[c].nlq_offset=c==0?512:c==1?516:514;
        m->nlq[c].vdr_in_max=1<<20;
    }
    assert(!plz_compose(&f,b,e,NULL) && !plz_compose(&f,b,e,md));
    for(int c=0;c<3;c++)m->nlq[c].linear_deadzone_slope=2048;
    h->disable_residual_flag=1;
    assert(!plz_compose(&f,b,e,md) && plz_row(b,0,0)[0]==512);
    h->disable_residual_flag=0;
    m->curves[2].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
    m->curves[2].mmr_order[0]=1;m->curves[2].mmr_coef[0][0][2]=1<<20;
    assert(plz_compose(&f,b,e,md));
    assert(plz_row(b,0,0)[0]==515 && plz_row(b,1,0)[0]==509 && plz_row(b,2,0)[0]==512);
    // Synthetic native decoder slot with row padding and interleaved chroma.
    static uint16_t y[128][136],uv[64][136];
    for(int i=0;i<128;i++)for(int x=0;x<128;x++){
        y[i][x]=512;
        if(i<64)uv[i][x]=(x&1)?514:513;
    }
    pp_frame src={.format=PP_FRAME_NV12_10,.width=128,.height=128,
        .planes={(uint8_t*)y,(uint8_t*)uv},.strides={272,272}};
    assert(plz_copy_main10(&b,&src));
    assert(plz_row(b,1,62)[63]==513 && plz_row(b,2,62)[63]==514);
    m->curves[1].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
    m->curves[1].mmr_order[0]=1;m->curves[1].mmr_coef[0][0][1]=1<<20;
    assert(plz_compose(&f,b,e,md));
    assert(plz_row(b,0,7)[1]==515 && plz_row(b,1,0)[1]==510 && plz_row(b,2,0)[1]==514);
    assert(y[7][1]==512 && uv[0][2]==513);
    // Strong luma corrections must saturate in both directions.
    plz_curve lut={0};
    uint16_t pixels[]={0,1,2,3,4,5,6,7},corrections[]={0,1,2,3,4,5,6,7};
    for(int k=0;k<8;k++){
        lut.mapped[k]=k/7.f;lut.residual[k]=(k-4)*.0625f;
    }
    plz_luma(&lut,pixels,corrections);
    for(int k=0;k<8;k++){
        float val=lut.mapped[k]+lut.residual[k];
        assert(pixels[k]==(val<0?0:val>1?1023:(int)(val*1023+.5f)));
    }
    // Compare the SIMD MMR and scalar paths at the right-edge tail.
    src.width=126;assert(plz_copy_main10(&b,&src));
    av_frame_free(&e);e=picture(128,514);e->width=126;
    m->curves[1].mmr_order[0]=3;
    m->curves[1].mmr_coef[0][1][3]=2048;m->curves[1].mmr_coef[0][2][4]=-1024;
    assert(plz_compose(&f,b,e,md));
    assert(plz_row(b,1,0)[62]==plz_row(b,1,0)[0]);
    av_frame_free(&e);av_frame_free(&b);
    b=picture(960,512);e=picture(480,514);
    assert(plz_compose(&f,b,e,md));
    assert(plz_row(b,0,959)[959]==515 && plz_row(b,2,479)[479]==512);
    av_frame_free(&b);av_frame_free(&e);
    b=picture(128,512);e=picture(64,514);
    m->nlq[0].linear_deadzone_slope=200;
    uint16_t *full=av_malloc(128*128*3);
    assert(full && plz_compose_planes(&f,b,e,md,full));
    // The authored residual changes the 12-bit picture even when it cannot
    // move the 10-bit compatibility code by a single step.
    assert(plz_row(b,0,0)[0]==512 && full[0]==2051 && full[128*128-1]==2051);
    av_free(full);
    e->pts=12345;
    pleazyng_dv_request();
    assert(!plz_compose_timed(&f,b,e,md,12346) && pleazyng_dv_status().state==PLZ_DV_ARMED);
    e->flags|=AV_FRAME_FLAG_CORRUPT;
    assert(!plz_compose(&f,b,e,md));
    assert(!plz_compose_timed(&f,b,e,md,12345) && pleazyng_dv_status().state==PLZ_DV_ARMED);
    e->flags&=~AV_FRAME_FLAG_CORRUPT;
    assert(plz_compose_timed(&f,b,e,md,12345));
    assert(pleazyng_dv_status().state==PLZ_DV_UNSUPPORTED_METADATA);
#if LIBAVUTIL_VERSION_MAJOR >= 59
    h->vdr_bit_depth=12;
    AVDOVIColorMetadata *color=av_dovi_get_color(md);
    color->signal_bit_depth=12;color->signal_eotf=UINT16_MAX;color->signal_full_range_flag=1;
    color->source_max_pq=3079;
    for(int i=0;i<9;i++){
        color->ycc_to_rgb_matrix[i]=color->rgb_to_lms_matrix[i]=(AVRational){!(i%4),1};
        if(i<3)color->ycc_to_rgb_offset[i]=(AVRational){1,i?2:16};
    }
    md->num_ext_blocks=1;
    AVDOVIDmData *l1=av_dovi_get_ext(md,0);
    l1->level=1;l1->l1=(AVDOVIDmLevel1){50,2999,1200};
    pleazyng_dv_request();assert(plz_compose_timed(&f,b,e,md,12345));
    assert(pleazyng_dv_status().state==PLZ_DV_PACKED && pleazyng_dv_status().packets==1);
    // Test the same path used by the software and native HEVC decoders.
    // A seek invalidates the old flip, including when the next PTS repeats.
    f.output=test_channel();
    AVFrame *base=rectangle(3840,2160,512),*enhancement=rectangle(1920,1080,514);
    for(int n=0;n<3;n++){
        enhancement->pts=n==2?42:41;
        if(n<2)test_arm();
        assert(plz_compose_timed(&f,base,enhancement,md,enhancement->pts));
        uint64_t token=f.frameToken;
        assert(!!token==(n<2) && pleazyng_dv_tiled());
        test_present(enhancement->pts);
        if(!n)plz_fel_reset(&f,0);
        if(n<2){
            pleazyng_dv_observe_flip(token,enhancement->pts-1);
            assert(!pleazyng_dv_observed());
            pleazyng_dv_observe_flip(token,enhancement->pts);
            assert(pleazyng_dv_observed()==(n==1));
        }
        test_complete(n!=0);
    }
    av_frame_free(&base);av_frame_free(&enhancement);
    puts("4K FEL to queued HDMI scanout and seek recovery passed");
    puts("FEL + authored FFmpeg metadata to 12-bit Standard DV carrier passed");
#endif
    for(int scale=1;scale<=2;scale++)for(int order=1;order<=3;order++)check_dual(md,scale,order);
    puts("FEL dual output matches scalar reconstruction for all six fixtures");
    av_frame_free(&b);av_frame_free(&e);av_free(md);plz_fel_reset(&f,1);
}
