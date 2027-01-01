// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise real FFmpeg ownership, PTS pairing and residual application.
#include <assert.h>
#include <stdio.h>
#include "fel.h"
#include "avc_test.h"

static AVFrame *frame(int width, int64_t stamp, int code) {
    AVFrame *f = av_frame_alloc();
    assert(f);
    f->format = AV_PIX_FMT_YUV420P10LE;
    f->width = f->height = width;
    f->pts = f->best_effort_timestamp = stamp;
    assert(av_frame_get_buffer(f, 32) == 0);
    for (int c = 0; c < 3; c++)
        for (int y = 0; y < (width >> !!c); y++)
            for (int x = 0; x < (width >> !!c); x++)
                plz_row(f,c,y)[x] = code;
    return f;
}

static void attach_rpu(AVFrame *b) {
    size_t size;
    AVDOVIMetadata *m = av_dovi_metadata_alloc(&size);
    assert(m);
    AVDOVIRpuDataHeader *h = av_dovi_get_header(m);
    h->bl_bit_depth = h->el_bit_depth = 10;
    h->coef_log2_denom = 10;
    AVDOVIDataMapping *map = av_dovi_get_mapping(m);
    map->nlq_method_idc = AV_DOVI_NLQ_LINEAR_DZ;
    for (int c = 0; c < 3; c++) {
        map->curves[c].num_pivots = 2;
        map->curves[c].pivots[1] = 1023;
        map->curves[c].mapping_idc[0] = AV_DOVI_MAPPING_POLYNOMIAL;
        map->curves[c].poly_order[0] = 1;
        map->curves[c].poly_coef[0][1] = 1024;
        map->nlq[c].nlq_offset = 512;
        map->nlq[c].linear_deadzone_slope = 2;
        map->nlq[c].vdr_in_max = 100;
    }
    AVFrameSideData *sd = av_frame_new_side_data(b, AV_FRAME_DATA_DOVI_METADATA, size);
    assert(sd);
    memcpy(sd->data, m, size);
    av_free(m);
}

static void test_single(void) {
    PlzLayers layers={0};
    AVDOVIDecoderConfigurationRecord cfg={.dv_profile=5,.bl_present_flag=1,.rpu_present_flag=1};
    assert(plz_profile5(&cfg));
    cfg.el_present_flag=1;assert(!plz_profile5(&cfg));
    cfg.el_present_flag=0;cfg.dv_bl_signal_compatibility_id=1;assert(!plz_profile5(&cfg));
    for(int profile=5;profile<=8;profile++){
        if(profile==6)continue;
        AVFrame *b=frame(16,42,400);
        assert(!plz_process_picture(&layers,b,profile));
        attach_rpu(b);
        AVDOVIMetadata *md=(AVDOVIMetadata *)plz_metadata(b);
        assert(md);
        // An FEL RPU lacking its matching enhancement picture must remain unchanged.
        assert(!plz_process_picture(&layers,b,profile));
        AVDOVIRpuDataHeader *header=av_dovi_get_header(md);
        header->disable_residual_flag=profile!=7;
        header->bl_video_full_range_flag=profile==5;
        av_dovi_get_color(md)->signal_color_space=profile==5?2:0;
        AVDOVIDataMapping *map=av_dovi_get_mapping(md);
        for(int c=0;c<3;c++){
            map->nlq[c].nlq_offset=map->nlq[c].linear_deadzone_slope=0;
            map->nlq[c].vdr_in_max=1024;
            map->curves[c].poly_coef[0][1]=512;
        }
        AVFrame *ref=av_frame_clone(b);
        uint8_t y[16*16],uv[16*8];
        assert(plz_process_to(&layers,b,profile,y,uv,16)==2);
        assert(y[0]==50 && uv[127]==50 && plz_row(b,0,0)[0]==400);
        uint8_t y10[16*16*2],uv10[16*8*2];
        assert(plz_process_packed(&layers,b,profile,y10,uv10,15,1)==0);
        assert(plz_process_packed(&layers,b,profile,y10,uv10,16,1)==2);
        assert(y10[0]==0 && y10[1]==50 && uv10[255]==50);
        assert(plz_process_picture(&layers,b,profile)==2);
        assert(plz_row(b,0,4)[7]==200 && plz_row(b,1,3)[4]==200 && !layers.composed);
        assert(plz_row(ref,0,4)[7]==400);
        av_frame_free(&ref);av_frame_free(&b);
    }
    puts("Profile 5, Profile 7 MEL, Profile 8 mapping and missing FEL rejection passed");
}

static void test_main10(void) {
    AVFrame *f=frame(34,0,0);
    uint8_t y[37*34*2],uv[37*17*2];
    memset(y,0xa5,sizeof y);memset(uv,0xa5,sizeof uv);
    for(int c=0;c<3;c++)for(int j=0;j<(34>>!!c);j++)
        for(int x=0;x<(34>>!!c);x++)plz_row(f,c,j)[x]=(34*j+x+257*c)&1023;
    assert(!plz_pack_main10(f,y,uv,33));
    f->flags|=AV_FRAME_FLAG_CORRUPT;
    assert(!plz_pack_main10(f,y,uv,37));
    f->flags&=~AV_FRAME_FLAG_CORRUPT;
    f->flags|=AV_FRAME_FLAG_DISCARD;
    assert(!plz_pack_main10(f,y,uv,37) && y[0]==0xa5 && uv[0]==0xa5);
    f->flags&=~AV_FRAME_FLAG_DISCARD;
    assert(plz_pack_main10(f,y,uv,37));
    for(int plane=0;plane<2;plane++)for(int j=0;j<(34>>plane);j++){
        const uint8_t *row=(plane?uv:y)+j*74;
        for(int x=0;x<34;x++){
            unsigned value=plz_row(f,plane?1+(x&1):0,j)[x>>plane];
            assert(row[2*x]==(uint8_t)(value<<6) && row[2*x+1]==(value>>2));
        }
        for(int i=68;i<74;i++)assert(row[i]==0xa5);
    }
    av_frame_free(&f);
    puts("Pitched Main10 base retained all 1024 luma codes and interleaved UV");
}

int main(void) {
    assert(plz_dolby_sample_entry(MKTAG('D','V','H','E')));
    assert(plz_dolby_sample_entry(MKTAG('d','v','h','1')));
    assert(plz_dolby_sample_entry(MKTAG('d','v','a','v')));
    assert(plz_dolby_sample_entry(MKTAG('D','V','A','1')));
    assert(plz_dolby_sample_entry(MKTAG('d','a','v','1')));
    assert(!plz_dolby_sample_entry(MKTAG('h','v','c','1')));
    assert(!plz_dolby_sample_entry(MKTAG('a','v','0','1')));
    assert(!plz_dolby_sample_entry(0));
    test_main10();
    test_single();
    game_test();
    AVDOVIDecoderConfigurationRecord cfg = {
        .dv_profile=7, .bl_present_flag=1, .el_present_flag=1,
        .rpu_present_flag=1, .dv_bl_signal_compatibility_id=6
    };
    assert(plz_compatible_transfer(&cfg)==AVCOL_TRC_SMPTE2084);
    cfg.dv_profile=5;
    assert(plz_compatible_transfer(&cfg)==AVCOL_TRC_UNSPECIFIED);
    cfg.dv_profile=8; cfg.el_present_flag=0; cfg.dv_bl_signal_compatibility_id=4;
    assert(plz_compatible_transfer(&cfg)==AVCOL_TRC_ARIB_STD_B67);
    uint8_t nested[] = {0,0,0,5,126,1,2,1,9};
    AVPacket base={.data=nested,.size=sizeof(nested),.pts=123,.dts=100,
                   .flags=AV_PKT_FLAG_DISCARD|AV_PKT_FLAG_KEY};
    AVPacket *p = plz_el_from_packet(&base,4);
    assert(p && p->pts==123 && p->dts==100 && p->flags==AV_PKT_FLAG_DISCARD);
    assert(p && p->size==7 && p->data[4]==2);
    av_packet_free(&p);
    base.flags=AV_PKT_FLAG_KEY;
    base.pts=AV_NOPTS_VALUE;
    p=plz_el_from_packet(&base,4);
    assert(p && p->pts==AV_NOPTS_VALUE && p->dts==100 && p->flags==AV_PKT_FLAG_DISCARD);
    assert(base.flags==AV_PKT_FLAG_KEY);
    av_packet_free(&p);
    base.pts=123;
    base.flags=AV_PKT_FLAG_CORRUPT;
    assert(!plz_el_from_packet(&base,4));
    base.flags=0;
    p=plz_el_from_packet(&base,4);
    assert(p && !p->flags);
    av_packet_free(&p);
    nested[3]=9;
    assert(!plz_el_packet(nested,sizeof(nested),4));
    for (int size=8; size<=16; size+=8) {
        PlzLayers s = {.enabled=1};
        AVFrame *b=frame(16,100,400);
        attach_rpu(b);
        AVFrame *ref=av_frame_clone(b);
        s.picture[s.count++]=frame(size,99,600);
        // A decoder-corrected timestamp contradicts this apparent match.
        s.picture[s.count++]=frame(size,100,600);
        s.picture[1]->best_effort_timestamp=101;
        s.picture[s.count++]=frame(size,101,520);
        s.picture[2]->flags|=AV_FRAME_FLAG_DISCARD;
        s.picture[s.count++]=frame(size,102,520);
        assert(!plz_layers_apply(&s,b) && s.count==2);
        b->best_effort_timestamp=b->pts=101;
        assert(!plz_layers_apply(&s,b) && s.count==1);
        assert(!s.composed && plz_row(b,0,0)[0]==400);
        b->best_effort_timestamp=b->pts=102;
        // Compare the actual pitched Switch queue against the 10-bit path.
        uint8_t y[19*16],uv[19*8];
        memset(y,0xff,sizeof y);memset(uv,0xff,sizeof uv);
        assert(av_frame_make_writable(b)==0);
        for(int c=0;c<3;c++)for(int row=0;row<(16>>!!c);row++)
            for(int x=0;x<(16>>!!c);x++)if(x!=15 && x!=7 && (x||row))
                plz_row(b,c,row)[x]=(c*200+row*17+x*3)%1000;
        assert(plz_process_to(&s,b,7,y,uv,19)==1 && !s.count && s.composed==1);
        assert(plz_row(b,0,15)[15]==400);
        s.picture[s.count++]=frame(size,102,520);
        uint8_t y10[19*16*2],uv10[19*8*2];
        memset(y10,0xff,sizeof y10);memset(uv10,0xff,sizeof uv10);
        assert(plz_process_packed(&s,b,7,y10,uv10,19,1)==1 && !s.count && s.composed==2);
        s.picture[s.count++]=frame(size,102,520);
        assert(plz_layers_apply(&s,b) && s.composed==3);
        for(int row=0;row<16;row++) {
            for(int x=0;x<16;x++){
                int i=2*(row*19+x);
                assert((y10[i]+256*y10[i+1])==64*plz_row(b,0,row)[x]);
                if(row<8)assert((uv10[i]+256*uv10[i+1])==64*plz_row(b,1+x%2,row)[x/2]);
                assert(y[row*19+x]==(plz_row(b,0,row)[x]>>2));
                if(row<8)assert(uv[row*19+x]==(plz_row(b,1+x%2,row)[x/2]>>2));
            }
            assert(y10[2*(row*19+16)]==255);
            if(row<8)assert(uv10[2*(row*19+16)]==255);
            assert(y[row*19+16]==255);
            if(row<8)assert(uv[row*19+16]==255);
        }
        assert(plz_row(b,0,15)[15]==415 && plz_row(b,2,7)[7]==415);
        assert(plz_row(ref,0,0)[0]==400);
        s.picture[s.count++]=frame(size,103,511);
        plz_layers_clear(&s);
        assert(!s.count && !s.composed && s.last==AV_NOPTS_VALUE);
        av_frame_free(&ref); av_frame_free(&b);
    }
    puts("Pitched NV12 reconstruction and matching ten-bit FEL samples passed");
    puts("FEL residual, half-resolution expansion, PTS, seek and base fallback passed");
}
