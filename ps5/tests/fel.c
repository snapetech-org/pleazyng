// SPDX-License-Identifier: GPL-3.0-or-later
#include "main10_fixture.h"
#include <assert.h>
#include <stdio.h>
#include <libavutil/time.h>
#include <libswscale/swscale.h>

extern void test_arm(void);
extern void test_acquire(int64_t pts);
extern void test_luma(int x,int y,unsigned code);
extern plz_dv_stream *test_channel(void);
extern void test_present(int64_t pts);
extern void test_expected(int64_t pts,unsigned code);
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
#if LIBAVUTIL_VERSION_MAJOR >= 59
// Slide a 4K viewport across padded decoder planes without timing generation.
static AVFrame *pattern(int scale){
    AVFrame *a=rectangle((3840+128)/scale,2160/scale,0);
    for(int c=0;c<3;c++)for(int y=0;y<(a->height>>!!c);y++){
        uint16_t *row=plz_row(a,c,y);
        for(int x=0;x<(a->width>>!!c);x++){
            int v=x*19+y*23+x*y+c*137;
            row[x]=scale==1?128+(v%768):480+(v%65);
        }
    }
    a->width=3840/scale;
    return a;
}
static AVFrame *viewport(AVFrame *a,int offset){
    AVFrame *view=av_frame_clone(a);
    assert(view);
    for(int c=0;c<3;c++)view->data[c]+=2*(offset>>!!c);
    return view;
}
// Independent half-resolution interpolation at even and odd positions.
// Stay below the packet rows, including both sides of SIMD and tile edges.
static void check_scanout(AVFrame *b,AVFrame *e,const plz_curve *t){
    const int xs[]={0,15,16,127,128,511,512,1919,1920,3838,3839};
    for(int y=2159;y>=128;y-=127){
        int row=y/2,other=row+((y&1)?1:-1);
        if(other>=1080)other=row;
        uint16_t *p=plz_row(e,0,row),*q=plz_row(e,0,other);
        for(size_t i=0;i<sizeof(xs)/sizeof(*xs);i++){
            int x=xs[i],l=x/2,r=l+((x&1) && x<3839);
            int el=(3*(p[l]+p[r])+q[l]+q[r]+4)/8;
            int bl=plz_row(b,0,y)[x];
            uint16_t code;
            plz_both(t,bl,el,bl,0,0,&code);
            test_luma(x,y,code);
        }
    }
}
static int compare_time(const void *a,const void *b){
    int64_t x=*(const int64_t*)a,y=*(const int64_t*)b;
    return (x>y)-(x<y);
}
#endif
// Simulate HEVC retaining its reference and the presenter holding an older
// composed frame across a resolution change and a seek.
static void check_references(AVDOVIMetadata *md,int scale){
    enum {w=972,h=76,pixels=w*h};
    plz_fel f={0};
    AVFrame *src=rectangle(w,h,0),*el=rectangle(w/scale,h/scale,514);
    src->pts=7123;src->chroma_location=AVCHROMA_LOC_TOPLEFT;
    AVFrameSideData *side=av_frame_new_side_data(src,AV_FRAME_DATA_SEI_UNREGISTERED,16);
    assert(side);memset(side->data,0xa5,16);
    for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++)for(int x=0;x<(w>>!!c);x++)
        plz_row(src,c,y)[x]=(x*17+y*53+c*131)&1023;
    AVFrame *ref=av_frame_clone(src),*held=av_frame_clone(src);
    uint16_t *want=av_malloc(pixels*3),*actual=av_malloc(pixels*3);
    assert(ref && held && want && actual && av_frame_make_writable(ref)>=0);
    assert(plz_compose_planes(&f,ref,el,md,want,NULL) && !f.displayPool);
    assert(plz_compose_planes(&f,held,el,md,actual,NULL) && f.displayPool);
    assert(held->pts==7123 && held->chroma_location==src->chroma_location);
    assert(held->extended_data==held->data && av_frame_is_writable(held));
    assert(av_frame_get_side_data(held,AV_FRAME_DATA_SEI_UNREGISTERED)->data[15]==0xa5);
    assert(!memcmp(actual,want,pixels*3));
    uint8_t *last=NULL;
    for(int pass=0;pass<2;pass++){
        AVFrame *next=av_frame_clone(src);
        assert(next && plz_compose(&f,next,el,md));
        assert(next->data[0]!=held->data[0] && (!last || last==next->data[0]));
        last=next->data[0];
        av_frame_free(&next);
    }
    AVFrame *small=picture(128,320),*other=av_frame_clone(small),*extra=picture(64,512);
    assert(other && plz_compose(&f,other,extra,md));
    plz_fel_reset(&f,0);
    assert(!f.displayPool && !f.displayBytes);
    for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
        assert(!memcmp(plz_row(held,c,y),plz_row(ref,c,y),2*(w>>!!c)));
        for(int x=0;x<(w>>!!c);x++)assert(plz_row(src,c,y)[x]==((x*17+y*53+c*131)&1023));
    }
    av_frame_free(&small);av_frame_free(&other);av_frame_free(&extra);
    av_frame_free(&src);av_frame_free(&ref);av_frame_free(&held);av_frame_free(&el);
    av_free(actual);av_free(want);plz_fel_reset(&f,1);
}
// Compare every 10-bit and 12-bit code with the scalar reference, including
// the final four columns, mixed MMR orders and both enhancement layer sizes.
static void check_dual(AVDOVIMetadata *md,int scale,int order,int other,int path){
    enum { width=236, pixels=width*width };
    AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    for(int c=1;path && c<3;c++){
        AVDOVIReshapingCurve *cv=m->curves+c;
        cv->mmr_order[0]=c==1?order:other;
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
    // Repeating textured groups, then a single discrepancy in each input
    // near the far edge. Rows below these exercise general video.
    for(int layer=0;layer<2;layer++){
        AVFrame *frame=layer?e:b;
        for(int c=0;c<3;c++)for(int y=0;y<(48>>!!c);y++){
            int period=(16>>!!c)/(layer?scale:1);
            for(int x=0;x<(frame->width>>!!c);x++)
                plz_row(frame,c,y)[x]=350+(x%period)*9+y+c;
            if(y==(8+layer*12+c*4)>>!!c)
                plz_row(frame,c,y)[7*period+1]+=59;
        }
    }
    AVFrame *ref=av_frame_clone(b),*display=av_frame_clone(b);
    assert(ref && av_frame_make_writable(ref)==0);
    assert(display && av_frame_make_writable(display)==0);
    uint16_t *actual=av_malloc(pixels*3),*expected=av_malloc(pixels*3);
    assert(actual && expected);
    plz_job scalar={ref,e,tables,0,expected,NULL},vector={b,e,tables,path,actual,NULL};
    plz_job compatibility={display,e,tables,path,NULL,NULL};
    plz_rows(&scalar,0,0,1,1);
    if(!path){
        plz_fel state={0};
        plz_map_rows(&state,b,e,tables,actual,NULL);
        plz_map_rows(&state,display,e,tables,NULL,NULL);
        plz_fel_reset(&state,1);
    }else{
        for(int job=0;job<7;job++)plz_rows(&vector,job,0,7,1);
        plz_rows(&compatibility,0,0,1,1);
    }
    assert(!memcmp(actual,expected,pixels*3));
    for(int c=0;c<3;c++)for(int y=0;y<(width>>!!c);y++){
        assert(!memcmp(plz_row(b,c,y),plz_row(ref,c,y),2*(width>>!!c)));
        assert(!memcmp(plz_row(display,c,y),plz_row(ref,c,y),2*(width>>!!c)));
    }
    av_frame_free(&display);
    av_free(actual);av_free(expected);
    av_frame_free(&b);av_frame_free(&ref);av_frame_free(&e);
}
// A padded, deliberately non-SIMD-aligned decoder slot. Compare against
// independently populated planar rows, including a non-vector tail, both
// enhancement sizes, every 12-bit carrier component and the display frame.
static void check_native(plz_fel *f,AVDOVIMetadata *md,int scale){
    enum { w=972,h=76,ys=w+5,cs=w+9,n=ys*h+cs*h/2+1 };
    uint16_t *slot=av_malloc(n*2),*expected=av_malloc(w*h*3),*actual=av_malloc(w*h*3);
    assert(slot && expected && actual);
    memset(slot,0xa5,n*2);
    uint16_t *y0=slot+1,*uv=y0+ys*h;
    pp_frame src={.format=PP_FRAME_NV12_10,.width=w,.height=h,.pts_us=123,
                  .planes={(uint8_t*)y0,(uint8_t*)uv},.strides={ys*2,cs*2}};
    AVFrame *b=rectangle(w,h,0),*e=rectangle(w/scale,h/scale,0),*dst=NULL;
    e->pts=123;
    for(int c=0;c<3;c++){
        for(int y=0;y<(h>>!!c);y++)for(int x=0;x<(w>>!!c);x++){
            uint16_t value=(x*67+y*101+c*53)&1023;
            plz_row(b,c,y)[x]=value;
            if(c)uv[y*cs+x*2+c-1]=value;else y0[y*ys+x]=value;
        }
        for(int y=0;y<(e->height>>!!c);y++)for(int x=0;x<(e->width>>!!c);x++)
            plz_row(e,c,y)[x]=(x*17+y+509+c)&1023;
    }
    b->chroma_location=f->native_chroma=AVCHROMA_LOC_TOP;
    e->chroma_location=AVCHROMA_LOC_BOTTOMLEFT;
    uint16_t *snapshot=av_memdup(slot,n*2);
    // Keep the input shared while preparing a display from the planar
    // decoder. The original and padded slots must both stay immutable.
    AVFrame *shared=av_frame_clone(b);
    AVFrame *inplace=av_frame_clone(b);
    assert(shared && inplace && av_frame_make_writable(inplace)==0);
    assert(plz_compose_planes(f,inplace,e,md,actual,NULL));
    assert(snapshot && plz_compose_planes(f,b,e,md,expected,NULL));
    assert(shared->data[0]!=b->data[0]);
    assert(!memcmp(actual,expected,w*h*3));
    plz_main10_view view;
    assert(plz_prepare_main10(&dst,&src,&view));
    dst->chroma_location=b->chroma_location;
    assert(plz_compose_planes(f,dst,e,md,actual,&view));
    assert(!memcmp(actual,expected,w*h*3));
    AVFrame *held=av_frame_clone(dst);
    f->frameToken=91;
    assert(held && !plz_compose_main10(f,&dst,&src,e,md,124) && !f->frameToken);
    assert(!plz_compose_main10(f,&dst,&src,e,md,AV_NOPTS_VALUE));
    src.pts_us=124;
    assert(!plz_compose_main10(f,&dst,&src,e,md,123));
    src.pts_us=123;
    assert(plz_compose_main10(f,&dst,&src,e,md,123) && !f->job.native);
    assert(dst->pts==123 && dst->data[0]!=held->data[0]);
    assert(dst->chroma_location==AVCHROMA_LOC_TOP);
    f->native_chroma=AVCHROMA_LOC_UNSPECIFIED;
    for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
        assert(!memcmp(plz_row(b,c,y),plz_row(held,c,y),2*(w>>!!c)));
        assert(!memcmp(plz_row(b,c,y),plz_row(inplace,c,y),2*(w>>!!c)));
        assert(!memcmp(plz_row(b,c,y),plz_row(dst,c,y),2*(w>>!!c)));
        for(int x=0;x<(w>>!!c);x++)
            assert(plz_row(shared,c,y)[x]==((x*67+y*101+c*53)&1023));
    }
    assert(!memcmp(slot,snapshot,n*2));
    av_frame_free(&shared);
    av_frame_free(&inplace);
    av_free(slot);av_free(snapshot);av_free(actual);av_free(expected);
    av_frame_free(&held);av_frame_free(&dst);av_frame_free(&b);av_frame_free(&e);
}
// Exercise the worker pool, non-vector tail, clipped domains and mixed
// mappings. Read the source again after dispatch to detect any writes.
static void check_single(plz_fel *f,AVDOVIMetadata *md){
    enum { w=970,h=54,pixels=w*h };
    plz_curve t[3];
    assert(plz_mapping_tables(md,t,8));
    AVFrame *b=rectangle(w,h,0);
    for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++)for(int x=0;x<(w>>!!c);x++)
        plz_row(b,c,y)[x]=(x*19+y*23+37*c+x*y)&1023;
    uint16_t *out=av_malloc(pixels*3);
    assert(out);
    plz_map_rows(f,b,NULL,t,out,NULL);
    enum {stride=w+15};
    uint16_t *slot=av_calloc(stride*h*3/2,2),*mapped=av_malloc(pixels*3);
    assert(slot && mapped);
    uint16_t *uv=slot+stride*h;
    for(int y=0;y<h;y++)memcpy(slot+y*stride,plz_row(b,0,y),2*w);
    for(int y=0;y<h/2;y++)for(int x=0;x<w/2;x++){
        uv[y*stride+2*x]=plz_row(b,1,y)[x];
        uv[y*stride+2*x+1]=plz_row(b,2,y)[x];
    }
    plz_main10_view view={(uint8_t*)slot,(uint8_t*)uv,2*stride,2*stride,NULL,0};
    AVFrame shape={.width=w,.height=h};
    plz_map_rows(f,&shape,NULL,t,mapped,&view);
    AVFrame *dst=NULL;
    assert(!f->job.native && !memcmp(mapped,out,pixels*3));
    pp_frame pane={.format=PP_FRAME_NV12_10,.width=w,.height=h,.pts_us=405,
                   .planes={view.luma,view.chroma},.strides={2*stride,2*stride}};
    uint16_t *copy=av_memdup(slot,stride*h*3);
    assert(copy && !plz_preview_main10(f,&dst,&pane,md,0));
    assert(plz_preview_main10(f,&dst,&pane,md,8));
    assert(pane.format==PP_FRAME_YUV420P10 && pane.planes[0]==dst->data[0] && !f->job.native);
    assert(!memcmp(copy,slot,stride*h*3));
    av_free(copy);av_free(slot);av_free(mapped);
    for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++)for(int x=0;x<(w>>!!c);x++){
        int code=plz_row(b,c,y)[x];
        assert(code==((x*19+y*23+37*c+x*y)&1023));
        int i=c?x:x/2,j=c?y:y/2;
        uint16_t *a=plz_row(b,0,j*2)+2*i,*d=plz_row(b,0,j*2+1)+2*i;
        int l=c?(a[0]+a[1]+d[0]+d[1]+2)/4:code;
        uint16_t expected;
        uint16_t display=plz_both(t+c,code,0,l,plz_row(b,1,j)[i],plz_row(b,2,j)[i],&expected);
        assert(plz_row(dst,c,y)[x]==display);
        int offset=c?pixels+(c-1)*(pixels/4):0;
        assert(out[offset+y*(w>>!!c)+x]==expected);
    }
    av_free(out);
    av_frame_free(&dst);
    av_frame_free(&b);
}
// Independent floating-point bilinear reference. Locate each output
// position first in base luma pixels, then EL luma, then EL samples.
static void check_grid(void){
    const int wide=!!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2);
    const double sx[]={0,0,.5,0,.5,0,.5},sy[]={.5,.5,.5,0,0,1,1};
    AVFrame *small=picture(118,0);
    for(int c=0;c<3;c++)for(int y=0;y<(118>>!!c);y++)for(int x=0;x<(118>>!!c);x++)
        plz_row(small,c,y)[x]=(x*7+y*197+x*y*9+13*c)&1023;
    for(int bl=0;bl<=AVCHROMA_LOC_BOTTOM;bl++)for(int el=0;el<=AVCHROMA_LOC_BOTTOM;el++){
        small->chroma_location=(enum AVChromaLocation)el;
        for(int c=0;c<3;c++){
            int n=118>>!!c;
            for(int y=0;y<2*n;y++){
                uint16_t line[236];
                plz_expand(line,small,c,y,(enum AVChromaLocation)bl,0);
                if(wide){
                    uint16_t vector[237];
                    vector[2*n]=0xbeef;
                    plz_expand(vector,small,c,y,(enum AVChromaLocation)bl,1);
                    assert(vector[2*n]==0xbeef && !memcmp(line,vector,2*n*sizeof(*line)));
                }
                double v=c?((2*y+sy[bl])*.5-.25-sy[el])*.5:y*.5-.25;
                v=fmax(0,fmin(n-1,v));
                int j=(int)v,j1=j+1<n?j+1:j;
                uint16_t *a=plz_row(small,c,j),*b=plz_row(small,c,j1);
                for(int x=0;x<2*n;x++){
                    double u=c?((2*x+sx[bl])*.5-sx[el])*.5:x*.5;
                    u=fmax(0,fmin(n-1,u));
                    int i=(int)u,i1=i+1<n?i+1:i;
                    double top=a[i]+(a[i1]-a[i])*(u-i),bottom=b[i]+(b[i1]-b[i])*(u-i);
                    assert(line[x]==(int)(top+(bottom-top)*(v-j)+.5));
                }
            }
        }
    }
    av_frame_free(&small);
}

static void check_padded_fixture(void){
    // Nineteen chroma pairs exercise both unaligned vectors and the tail.
    AVFrame *frame=rectangle(38,6,0);
    main10_fixture fixture={0};
    for(int y=0;y<3;y++)for(int x=0;x<19;x++){
        plz_row(frame,1,y)[x]=y*100+x;
        plz_row(frame,2,y)[x]=900-y*100-x;
    }
    assert(fill_main10(&fixture,frame,123));
    for(int y=0;y<3;y++){
        const uint16_t *uv=(const uint16_t*)(fixture.slot.planes[1]+y*fixture.slot.strides[1]);
        for(int x=0;x<19;x++){
            assert(uv[2*x]==y*100+x);
            assert(uv[2*x+1]==900-y*100-x);
        }
    }
    av_free(fixture.storage);
    av_frame_free(&frame);
}

static void check_plain_repeat(void){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return;
    plz_curve t={0};
    for(int i=0;i<1024;i++){
        t.mapped[i]=i/1024.f;
        t.residual[i]=(i-512)/4096.f;
    }
    // Two groups, one full vector and an odd tail. A single difference
    // in either input must defeat reuse even inside the final vector.
    enum { W=279 };
    uint16_t a[W],e[W],want[W],full[W],expected[W];
    for(int carrier=0;carrier<=1;carrier++)for(int edit=0;edit<3;edit++){
        for(int i=0;i<W;i++){
            a[i]=(i%16)*61;
            e[i]=480+(i%16)*5;
        }
        if(edit==1)a[119]+=7;
        if(edit==2)e[117]+=31;
        memcpy(want,a,sizeof(a));
        plz_plain_row(&t,want,e,carrier?expected:NULL,W);
        plz_plain_wide(&t,a,e,carrier?full:NULL,W);
        assert(!memcmp(a,want,sizeof(a)));
        if(carrier)assert(!memcmp(full,expected,sizeof(full)));
    }
}

int main(int argc,char **argv){
    check_grid();
    check_plain_repeat();
    check_padded_fixture();
    plz_fel selected={0};
    plz_auto_output(&selected,3840,2160);
    assert(!selected.auto_attempted);
    assert(plz_apply_rpu(&selected,5));
    assert(!plz_apply_rpu(&selected,7) && !plz_apply_rpu(&selected,8));
    selected.auto_output=selected.preview=1;
    assert(plz_apply_rpu(&selected,7) && plz_apply_rpu(&selected,8));
    plz_auto_output(&selected,3840,2160);
    assert(!selected.auto_attempted && !plz_single_wanted(&selected));
    selected.preview=0;
    assert(!pleazyng_dv_auto_ready() && !plz_single_wanted(&selected));
    plz_auto_output(&selected,3840,2160);
    assert(!selected.auto_attempted && !plz_single_wanted(&selected));
    selected.auto_attempted=1;
    plz_fel_reset(&selected,0);
    assert(selected.auto_output && !selected.auto_attempted);
    assert(plz_base_threads(3840,1600,4,FF_THREAD_FRAME)==7);
    assert(plz_base_threads(1920,1080,4,FF_THREAD_FRAME)==4);
    assert(plz_base_threads(3840,2160,3,FF_THREAD_FRAME)==3);
    assert(plz_base_threads(3840,2160,4,FF_THREAD_SLICE)==4);
    assert(argc==2);
    FILE *file=fopen(argv[1],"rb");assert(file);
    uint8_t data[65536],wrapped[131072];
    int len=fread(data,1,sizeof data,file);fclose(file);
    assert(len>8 && (size_t)len<sizeof data);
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
    f.queue[f.count++]=av_frame_clone(e);
    f.queue[f.count++]=av_frame_clone(e);
    f.queue[f.count++]=av_frame_clone(e);
    f.queue[1]->pts++;
    assert(!plz_fel_take(&f,41708) && f.count==1);
    AVFrame *next=plz_fel_take(&f,41709);
    assert(next && !f.count);
    av_frame_free(&next);
    av_frame_free(&e);
    plz_fel_reset(&f,0);
    plz_fel_feed(&f,&p);plz_fel_feed(&f,NULL);
    assert(f.count==1);plz_fel_reset(&f,0);assert(!f.count);
    p.flags=AV_PKT_FLAG_CORRUPT;
    plz_fel_feed(&f,&p);
    assert(!f.count && !f.pending && !f.unresolved);
    p.flags=AV_PKT_FLAG_DISCARD;
    plz_fel_feed(&f,&p);
    assert(!f.count && !f.unresolved);
    p.flags=0;
    const int64_t saved_pts=p.pts;
    p.pts=AV_NOPTS_VALUE;
    plz_fel_feed(&f,&p);
    assert(!f.count && !f.unresolved);
    p.pts=saved_pts;
    plz_fel_feed(&f,&p);plz_fel_feed(&f,NULL);
    assert(f.count==1 && !f.unresolved && f.queue[0]->pts==saved_pts);
    plz_fel_reset(&f,0);
    // A buffered picture allows the next EL send to overlap composition.
    // Exercise seek and close with the packet still owned by the worker.
    for(int trial=0;trial<10;trial++){
        plz_fel stream={.enabled=1,.length_bytes=4};
        int64_t stamp=p.pts-(trial==1?0:1);
        stream.queue[stream.count++]=picture(64,320);
        stream.queue[0]->pts=stamp;
        plz_fel_feed(&stream,&p);
        assert(stream.pending && stream.sender);
        if(trial==0){
            AVFrame *ready=plz_fel_take(&stream,stamp);
            assert(ready && stream.pending && plz_row(ready,0,0)[0]==320);
            av_frame_free(&ready);
            plz_fel_feed(&stream,NULL);
            ready=plz_fel_take(&stream,p.pts);
            assert(ready && !stream.pending && !stream.count);
            av_frame_free(&ready);
        }else if(trial==1){
            // An incoming duplicate must force a join before matching.
            AVFrame *ready=plz_fel_take(&stream,stamp);
            assert(!stream.pending && !ready);
        }else if(trial%2){
            plz_fel_reset(&stream,0);
            assert(!stream.sender && !stream.pending && !stream.unresolved && !stream.count);
            plz_fel_feed(&stream,&p);
            plz_fel_feed(&stream,NULL);
            AVFrame *ready=plz_fel_take(&stream,p.pts);
            assert(ready && !stream.count);
            av_frame_free(&ready);
        }
        plz_fel_reset(&stream,1);
        assert(!stream.sender && !stream.pending && !stream.ctx && !stream.count);
    }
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
    // Identity maps every 10-bit code to the same 10-bit value and
    // exactly four times that value in a 12-bit carrier.
    {
        plz_curve identity[3];
        h->disable_residual_flag=1;
        assert(plz_mapping_tables(md,identity,8));
        check_single(&f,md);
        // An otherwise identity luma curve with a quarter-code offset
        // stays unchanged in the pane but must retain the 12-bit delta.
        m->curves[0].poly_coef[0][0]=256;
        check_single(&f,md);
        m->curves[0].poly_coef[0][0]=0;
        for(int code=0;code<1024;code++){
            uint16_t twelve=0;
            assert(plz_both(identity,code,0,code,512,512,&twelve)==code);
            assert(twelve==4*code);
        }
        assert(plz_code(1.f,1024)==1023 && plz_code(1.f,4096)==4095);
        m->curves[0].pivots[0]=64;m->curves[0].pivots[1]=940;
        m->curves[1].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
        m->curves[1].mmr_order[0]=1;m->curves[1].mmr_coef[0][0][0]=1<<20;
        assert(plz_mapping_tables(md,identity,8));
        check_single(&f,md);
        assert(plz_sample(identity+1,512,0,1,512,512)==64);
        assert(plz_sample(identity+1,512,0,1023,512,512)==940);
        // Typical HLG mapping has clipped luma and two full-domain MMR
        // curves. Exercise both vector widths against scalar expectations.
        m->curves[2].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
        m->curves[2].mmr_order[0]=3;m->curves[2].mmr_coef[0][2][0]=1<<20;
        check_single(&f,md);
        int cpu=av_get_cpu_flags();
        av_force_cpu_flags(cpu&~AV_CPU_FLAG_AVX2);
        check_single(&f,md);
        av_force_cpu_flags(cpu);
        m->curves[2].mapping_idc[0]=AV_DOVI_MAPPING_POLYNOMIAL;
        m->curves[2].mmr_coef[0][2][0]=0;
        m->curves[0].pivots[0]=0;m->curves[0].pivots[1]=1023;
        m->curves[1].mapping_idc[0]=AV_DOVI_MAPPING_POLYNOMIAL;
        m->curves[1].mmr_coef[0][0][0]=0;
        h->disable_residual_flag=0;
    }
    assert(!plz_compose(&f,b,e,NULL) && !plz_compose(&f,b,e,md));
    for(int c=0;c<3;c++)m->nlq[c].linear_deadzone_slope=2048;
    for(int c=0;c<3;c++){
        m->curves[c].pivots[0]=60+c;
        m->curves[c].pivots[1]=940+c;
        m->curves[c].poly_order[0]=2;
        m->curves[c].poly_coef[0][2]=(c-1)*350000;
    }
    for(int scale=1;scale<=2;scale++)check_dual(md,scale,1,1,0);
    check_native(&f,md,1);check_native(&f,md,2);
    for(int c=0;c<3;c++){
        m->curves[c].pivots[0]=0;m->curves[c].pivots[1]=1023;
        m->curves[c].poly_order[0]=1;m->curves[c].poly_coef[0][2]=0;
    }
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
    AVFrame *held=av_frame_clone(b);
    assert(held);
    src.strides[1]++;
    assert(!plz_copy_main10(&b,&src));
    src.strides[1]--;
    src.pts_us=77;
    assert(plz_copy_main10(&b,&src) && b->pts==77);
    assert(plz_row(held,0,0)[0]==515);
    av_frame_free(&held);
    assert(plz_row(b,1,62)[63]==513 && plz_row(b,2,62)[63]==514);
    m->curves[1].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
    m->curves[1].mmr_order[0]=1;m->curves[1].mmr_coef[0][0][1]=1<<20;
    assert(plz_compose(&f,b,e,md));
    assert(plz_row(b,0,7)[1]==515 && plz_row(b,1,0)[1]==510 && plz_row(b,2,0)[1]==514);
    assert(y[7][1]==512 && uv[0][2]==513);
    check_native(&f,md,1);check_native(&f,md,2);
    // Strong luma corrections must saturate in both directions.
    plz_curve lut={0};
    uint16_t pixels[]={0,1,2,3,4,5,6,7},corrections[]={0,1,2,3,4,5,6,7};
    for(int k=0;k<8;k++){
        lut.mapped[k]=k/7.f;lut.residual[k]=(k-4)*.0625f;
    }
    plz_luma(&lut,pixels,corrections);
    for(int k=0;k<8;k++){
        float val=lut.mapped[k]+lut.residual[k];
        assert(pixels[k]==(val<0?0:val>=1?1023:(int)(val*1024+.5f)));
    }
    // Compare the SIMD MMR and scalar paths at the right-edge tail.
    src.width=126;assert(plz_copy_main10(&b,&src));
    av_frame_free(&e);e=picture(128,514);e->width=126;
    m->curves[1].mmr_order[0]=3;
    m->curves[1].mmr_coef[0][1][3]=2048;m->curves[1].mmr_coef[0][2][4]=-1024;
    check_references(md,1);check_references(md,2);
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
    assert(full && plz_compose_planes(&f,b,e,md,full,NULL));
    // The authored residual changes the 12-bit picture even when it cannot
    // move the 10-bit compatibility code by a single step.
    assert(plz_row(b,0,0)[0]==512 && full[0]==2049 && full[128*128-1]==2049);
    av_free(full);
    e->pts=12345;
    pleazyng_dv_request();
    assert(!plz_compose_timed(&f,b,e,md,12346) && pleazyng_dv_status().state==PLZ_DV_ARMED);
    b->pts=12344;
    f.frameToken=99;
    assert(!plz_compose_timed(&f,b,e,md,12345) && !f.frameToken);
    assert(pleazyng_dv_status().state==PLZ_DV_ARMED);
    b->best_effort_timestamp=12345;
    e->flags|=AV_FRAME_FLAG_CORRUPT;
    assert(!plz_compose(&f,b,e,md));
    assert(!plz_compose_timed(&f,b,e,md,12345) && pleazyng_dv_status().state==PLZ_DV_ARMED);
    e->flags&=~AV_FRAME_FLAG_CORRUPT;
    e->flags|=AV_FRAME_FLAG_DISCARD;
    assert(!plz_compose_timed(&f,b,e,md,12345) && !f.frameToken);
    e->flags&=~AV_FRAME_FLAG_DISCARD;
    b->flags|=AV_FRAME_FLAG_DISCARD;
    assert(!plz_compose_timed(&f,b,e,md,12345) && !f.frameToken);
    b->flags&=~AV_FRAME_FLAG_DISCARD;
    e->best_effort_timestamp=12346;
    assert(!plz_compose_timed(&f,b,e,md,12345) && pleazyng_dv_status().state==PLZ_DV_ARMED);
    e->best_effort_timestamp=AV_NOPTS_VALUE;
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
    uint16_t *scratch=NULL;
    for(int n=0;n<3;n++){
        enhancement->pts=n==2?42:41;
        if(n<2)test_arm();
        assert(plz_compose_timed(&f,base,enhancement,md,enhancement->pts));
        assert(f.scratch && f.scratchBytes==3840*2160*3);
        if(n==1)scratch=f.scratch;
        if(n==2)assert(scratch==f.scratch);
        uint64_t token=f.frameToken;
        assert(!!token==(n<2) && pleazyng_dv_tiled());
        test_present(enhancement->pts);
        if(!n){plz_fel_reset(&f,0);assert(!f.scratch && !f.scratchBytes && !f.curveStorage);}
        if(n<2){
            pleazyng_dv_observe_flip(token,enhancement->pts-1);
            assert(!pleazyng_dv_observed());
            pleazyng_dv_observe_flip(token,enhancement->pts);
            assert(pleazyng_dv_observed()==(n==1));
        }
        test_complete(n!=0);
    }
    // Keep the decoder reference live and exercise the ordinary output
    // queue after the one-shot probe. Every frame must reach the mock sink.
    const char *requested=getenv("PLEAZYNG_FEL_FRAMES");
    int frames=requested?atoi(requested):4;
    assert(frames>=1 && frames<=43200);
    void *curves=f.curveStorage;
    assert(curves && scratch);
    int late=0;
    int64_t total=0,peak=0;
    AVFrame *reference=pattern(1),*residual=pattern(2);
    plz_curve scalar[3];
    assert(plz_fel_tables(md,scalar) && scalar[0].plain);
    int64_t *times=av_malloc_array(frames,sizeof(*times));
    assert(times);
    for(int n=0;n<frames;n++){
        int64_t pts=1000000+(int64_t)n*1000000/24;
        AVFrame *input=viewport(reference,4*(n%33));
        AVFrame *el=viewport(residual,2*(n%33));
        AVFrame *display=av_frame_clone(input);
        assert(display);
        uint16_t first=plz_row(input,0,0)[0];
        display->pts=el->pts=pts;
        int64_t start=av_gettime_relative();
        assert(plz_compose_timed(&f,display,el,md,pts));
        assert(!f.frameToken && curves==f.curveStorage && scratch==f.scratch);
        test_acquire(pts);
        check_scanout(input,el,scalar);
        test_complete(1);
        int64_t elapsed=av_gettime_relative()-start;
        times[n]=elapsed;
        total+=elapsed;
        if(elapsed>peak)peak=elapsed;
        if(elapsed*24>1000000)late++;
        assert(display->data[0]!=input->data[0] && plz_row(input,0,0)[0]==first);
        av_frame_free(&display);
        av_frame_free(&input);
        av_frame_free(&el);
    }
    av_frame_free(&reference);
    av_frame_free(&residual);
    qsort(times,frames,sizeof(*times),compare_time);
    printf("4K FEL compose and mock scanout: %d frames, %d late, %.2f ms mean, %.2f ms p95, %.2f ms peak\n",
           frames,late,total/(1000.*frames),times[(frames*95-1)/100]/1000.,peak/1000.);
    av_free(times);
    plz_fel_reset(&f,0); // The next fixture seeks back to PTS 43.
    AVDOVINLQParams original[3];
    memcpy(original,m->nlq,sizeof(original));
    test_arm();
    assert(!plz_single_carrier(&f,base,md,7,43)); // FEL must retain its residual
    assert(pleazyng_dv_status().state==PLZ_DV_ARMED);
    for(int c=0;c<3;c++)m->nlq[c]=(AVDOVINLQParams){.vdr_in_max=1<<20};
    for(int profile=7;profile<=8;profile++){
        h->disable_residual_flag=profile==8;
        test_arm();
        assert(!plz_single_carrier(&f,base,md,profile,AV_NOPTS_VALUE));
        assert(pleazyng_dv_status().state==PLZ_DV_ARMED);
        base->pts=42;
        assert(!plz_single_carrier(&f,base,md,profile,43));
        assert(pleazyng_dv_status().state==PLZ_DV_ARMED);
        base->pts=AV_NOPTS_VALUE;
        uint64_t probe=plz_single_carrier(&f,base,md,profile,43);
        assert(probe && pleazyng_dv_tiled() && plz_row(base,0,0)[0]==512);
        test_expected(43,2048);
        if(profile==7)plz_fel_reset(&f,0);
        pleazyng_dv_observe_flip(probe,43);
        assert(pleazyng_dv_observed()==(profile==8));
        test_complete(profile==8);
    }
    h->bl_video_full_range_flag=1;
    color->signal_color_space=2;
    color->ycc_to_rgb_offset[0]=(AVRational){0,1};
    test_arm();
    uint64_t ipt=plz_single_carrier(&f,base,md,5,44);
    assert(ipt && pleazyng_dv_tiled() && plz_row(base,0,0)[0]==512);
    test_expected(44,2048);
    pleazyng_dv_observe_flip(ipt,44);
    assert(pleazyng_dv_observed());
    test_complete(1);
    color->signal_color_space=0;
    color->ycc_to_rgb_offset[0]=(AVRational){1,16};
    h->bl_video_full_range_flag=0;
    const int pitch=3840+32;
    uint16_t *surface=av_malloc(pitch*2160*3);
    assert(surface);
    for(int i=0;i<pitch*2160*3/2;i++)surface[i]=512;
    pp_frame native={.format=PP_FRAME_NV12_10,.width=3840,.height=2160,
                     .planes={(uint8_t*)surface,(uint8_t*)(surface+pitch*2160)},.strides={pitch*2,pitch*2}};
    for(int profile=7;profile<=8;profile++){
        h->disable_residual_flag=profile==8;
        native.pts_us=profile+38;
        test_arm();
        assert(!plz_single_main10(&f,&native,md,profile,native.pts_us-1));
        pp_frame bad=native;
        bad.strides[0]=7679;
        assert(!plz_single_main10(&f,&bad,md,profile,native.pts_us));
        bad=native;bad.strides[1]--;
        assert(!plz_single_main10(&f,&bad,md,profile,native.pts_us));
        bad=native;bad.planes[1]++;
        assert(!plz_single_main10(&f,&bad,md,profile,native.pts_us));
        bad=native;bad.height=2162;
        assert(!plz_single_main10(&f,&bad,md,profile,native.pts_us));
        assert(pleazyng_dv_status().state==PLZ_DV_ARMED);
        uint64_t probe=plz_single_main10(&f,&native,md,profile,native.pts_us);
        assert(probe && pleazyng_dv_tiled() && !f.job.native);
        test_expected(native.pts_us,2048);
        pleazyng_dv_observe_flip(probe,native.pts_us);
        assert(pleazyng_dv_observed());
        test_complete(1);
    }
    for(int i=0;i<pitch*2160*3/2;i++)assert(surface[i]==512);
    av_free(surface);
    memcpy(m->nlq,original,sizeof(original));
    h->disable_residual_flag=0;
    puts("4K Profile 5, MEL and Profile 8 opponent pictures, tiled carrier and seek recovery passed");
    av_frame_free(&base);av_frame_free(&enhancement);
    puts("4K FEL to queued HDMI scanout and seek recovery passed");
    puts("FEL + authored FFmpeg metadata to 12-bit Standard DV carrier passed");
#endif
    int paths=(av_get_cpu_flags()&AV_CPU_FLAG_AVX2)?2:1;
    for(int path=1;path<=paths;path++)for(int scale=1;scale<=2;scale++)
        for(int order=1;order<=3;order++)for(int other=1;other<=3;other++)
            check_dual(md,scale,order,other,path);
    h->disable_residual_flag=1;
    check_single(&f,md);
    m->curves[0].mapping_idc[0]=AV_DOVI_MAPPING_MMR;
    m->curves[0].mmr_order[0]=1;
    m->curves[0].mmr_coef[0][0][4]=1<<20;
    check_single(&f,md);
    puts("Single-layer 12-bit worker output matches scalar codes with unchanged base planes");
    printf("FEL display and carrier match scalar reconstruction for %d MMR and layer combinations\n",paths*18);
    av_frame_free(&b);av_frame_free(&e);av_free(md);plz_fel_reset(&f,1);
}
