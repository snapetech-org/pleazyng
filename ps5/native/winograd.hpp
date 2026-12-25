// SPDX-License-Identifier: GPL-3.0-or-later
// Full float32 Winograd F(2,3). A 4x4 input tile produces all four output
// samples, without subsampling, pruning or changing any trained weight.
enum {PLZ_TILES=6,PLZ_MAX_FEATURES=96,PLZ_PATCH=PLZ_TILES*16*PLZ_MAX_FEATURES};
static int plz_size_add(size_t a,size_t b,size_t *out){
    if(b>SIZE_MAX-a)return 0;
    *out=a+b;
    return 1;
}
static int plz_size_mul(size_t a,size_t b,size_t *out){
    if(a && b>SIZE_MAX/a)return 0;
    *out=a*b;
    return 1;
}
// Use tile transforms on the full-width 16-channel residual stages as
// well as the wider stages. The asymmetric 6-to-16 input stays direct.
static int plz_tiled(const plz_layer *l){
    return l->k==3 && l->stride==1 && l->ic==l->oc && l->ic>=16 &&
           l->ic<=PLZ_MAX_FEATURES && !(l->ic%16);
}
static void plz_winograd_weights(plz_anvil *a){
    const plz_spec *s=a->spec;
    size_t words=0;
    for(int n=0;n<s->count;n++){
        const plz_layer *l=&s->layers[n];
        if(plz_tiled(l)){
            size_t layer_words;
            if(!plz_size_mul(16,(size_t)l->ic,&layer_words) ||
               !plz_size_mul(layer_words,(size_t)l->oc,&layer_words) ||
               !plz_size_add(words,layer_words,&words))return;
        }
    }
    if(!words)return;
    size_t scratch_words,total_words,bytes;
    if(!plz_size_mul(2,PLZ_PATCH,&scratch_words) ||
       !plz_size_mul(scratch_words,8,&scratch_words) ||
       !plz_size_add(words,scratch_words,&total_words) ||
       !plz_size_mul(total_words,sizeof(float),&bytes))return;
    float *buf=av_malloc(bytes);
    if(!buf)return;
    a->transforms=buf;a->scratch=buf+words;
    for(int n=0;n<s->count;n++){
        const plz_layer *l=&s->layers[n];
        int c=l->ic;
        if(!plz_tiled(l))continue;
        a->win[n]=buf;
        const float *base=a->model+l->weights+c;
        for(int o=0;o<c;o+=16)for(int i=0;i<16*c;i++){
            const float *k=base+o*9*c+i;
            float t[4][3];
            for(int j=0;j<3;j++){
                float x=k[j*16*c],y=k[(3+j)*16*c],z=k[(6+j)*16*c];
                t[0][j]=x;t[1][j]=(x+y+z)*.5f;t[2][j]=(x-y+z)*.5f;t[3][j]=z;
            }
            for(int r=0;r<4;r++){
                float x=t[r][0],y=t[r][1],z=t[r][2];
                float *v=buf+4*r*c*c+o*c+i;
                v[0]=x;v[c*c]=(x+y+z)*.5f;v[2*c*c]=(x-y+z)*.5f;v[3*c*c]=z;
            }
        }
        buf+=16*c*c;
    }
}

#define PLZ_WIDE __attribute__((target("avx2,fma")))
PLZ_WIDE static void plz_tile_pair(plz_anvil *a,const plz_layer *l,int y,int worker){
    int c=l->ic,w=l->w;
    const float *bias=a->model+l->weights;
    float *src=a->scratch+worker*2*PLZ_PATCH,*dst=src+PLZ_PATCH;
    float *output[]={plz_anvil_write_row(a,l->dst,y,c),plz_anvil_write_row(a,l->dst,y+1,c)};
    const float *rows[4];
    for(int r=0;r<4;r++)rows[r]=plz_anvil_row(a,l->src,y-1+r);
    for(int x=0;x<w;x+=PLZ_TILES*2){
        const int n=w-x<2*PLZ_TILES?(w-x)/2:PLZ_TILES;
        const int pitch=PLZ_TILES*c;
        for(int tile=0;tile<PLZ_TILES;tile++){
            int start=x+2*(tile<n?tile:0);
            for(int i=0;i<c;i+=8){
                __m256 t[4][4];
                for(int r=0;r<4;r++){
                    const float *p=rows[r]+start*c+i;
                    __m256 p0=_mm256_loadu_ps(p),p1=_mm256_loadu_ps(p+c),p2=_mm256_loadu_ps(p+2*c),p3=_mm256_loadu_ps(p+3*c);
                    t[0][r]=p0-p2;t[1][r]=p1+p2;t[2][r]=p2-p1;t[3][r]=p1-p3;
                }
                for(int col=0;col<4;col++){
                    float *out=src+col*pitch+tile*c+i;
                    _mm256_storeu_ps(out,t[col][0]-t[col][2]);
                    _mm256_storeu_ps(out+4*pitch,t[col][1]+t[col][2]);
                    _mm256_storeu_ps(out+8*pitch,t[col][2]-t[col][1]);
                    _mm256_storeu_ps(out+12*pitch,t[col][1]-t[col][3]);
                }
            }
        }
        const float *k=a->win[l->dst-1];
        for(int m=0;m<16;m++)for(int o=0;o<c;o+=16){
            __m256 a0={0},a1={0},a2={0},a3={0},a4={0},a5={0},b0={0},b1={0},b2={0},b3={0},b4={0},b5={0};
            const float *d=src+m*pitch;
            for(int j=0;j<c;j++,k+=16){
                __m256 f=_mm256_loadu_ps(k),g=_mm256_loadu_ps(k+8);
#define PLZ_TMAC(I) do {__m256 v=_mm256_broadcast_ss(d+I*c+j); \
                a##I=_mm256_fmadd_ps(v,f,a##I);b##I=_mm256_fmadd_ps(v,g,b##I);}while(0)
                PLZ_TMAC(0);PLZ_TMAC(1);PLZ_TMAC(2);PLZ_TMAC(3);PLZ_TMAC(4);PLZ_TMAC(5);
#undef PLZ_TMAC
            }
            float *v=dst+m*pitch+o;
#define PLZ_TSTORE(I) do{_mm256_storeu_ps(v+I*c,a##I);_mm256_storeu_ps(v+I*c+8,b##I);}while(0)
            PLZ_TSTORE(0);PLZ_TSTORE(1);PLZ_TSTORE(2);PLZ_TSTORE(3);PLZ_TSTORE(4);PLZ_TSTORE(5);
#undef PLZ_TSTORE
        }
        for(int tile=0;tile<n;tile++)for(int o=0;o<c;o+=8){
            __m256 t[2][4];
            for(int r=0;r<4;r++){
                const float *p=dst+r*4*pitch+tile*c+o;
                __m256 p0=_mm256_loadu_ps(p),p1=_mm256_loadu_ps(p+pitch),p2=_mm256_loadu_ps(p+2*pitch),p3=_mm256_loadu_ps(p+3*pitch);
                t[0][r]=p0+p1+p2;t[1][r]=p1-p2-p3;
            }
            for(int r=0;r<2;r++){
                int at=(x+2*tile+1)*c+o;
                float *out=output[r]+at;
                const float *skip=l->skip>=0?plz_anvil_row(a,l->skip,y+r)+at:NULL;
                for(int col=0;col<2;col++){
                    __m256 v=r?t[col][1]-t[col][2]-t[col][3]:t[col][0]+t[col][1]+t[col][2];
                    v+=_mm256_loadu_ps(bias+o);
                    if(skip)v+=_mm256_loadu_ps(skip+col*c);
                    if(l->relu)v=_mm256_max_ps(v,_mm256_setzero_ps());
                    _mm256_storeu_ps(out+col*c,v);
                }
            }
        }
    }
}
#undef PLZ_WIDE
