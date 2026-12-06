// Tiny toon rasterizer for Elisabeth: orthographic camera, z-buffer, texture-ramp shading, inverted-hull outline.
#include <math.h>
#include <string.h>
#include <stdlib.h>
typedef struct { int w,h; const float* px; } Tex;
static void samp(const Tex* t,float u,float v,float* o){
    if(!t||!t->px){o[0]=o[1]=o[2]=1;return;}
    u=u-floorf(u); v=1.0f-v; v=v-floorf(v);
    float x=u*t->w-0.5f,y=v*t->h-0.5f; int x0=(int)floorf(x),y0=(int)floorf(y); float fx=x-x0,fy=y-y0;
    for(int c=0;c<3;c++){
        int xa=(x0%t->w+t->w)%t->w, xb=((x0+1)%t->w+t->w)%t->w, ya=(y0%t->h+t->h)%t->h, yb=((y0+1)%t->h+t->h)%t->h;
        float a=t->px[(ya*t->w+xa)*3+c], b=t->px[(ya*t->w+xb)*3+c], d=t->px[(yb*t->w+xa)*3+c], e=t->px[(yb*t->w+xb)*3+c];
        o[c]=(a*(1-fx)+b*fx)*(1-fy)+(d*(1-fx)+e*fx)*fy;
    }
}
// mode 0: outline pass (back faces, vertices pushed along normals by 'ow'), flat colour
// mode 1: shaded pass (front faces)
void draw_mesh(int W,int H,float* rgba,float* zbuf,
               const float* V,const float* N,int T,const int* tri,const float* uv,
               float scale,float cx,float cy,int mode,float ow,const float* ocol,
               const float* L,int t1w,int t1h,const float* t1,int t2w,int t2h,const float* t2,int t3w,int t3h,const float* t3,
               float shadeThresh,int useShadowTex,float zbias,const float* tint,int* idbuf,const unsigned char* flat,const float* skin){
    Tex c1={t1w,t1h,t1},c2={t2w,t2h,t2},sh={t3w,t3h,t3};
    for(int t=0;t<T;t++){
        float sx[3],sy[3],sz[3],nx[3],ny[3],nz[3];
        for(int k=0;k<3;k++){
            int i=tri[t*3+k];
            float x=V[i*3],y=V[i*3+1],z=V[i*3+2];
            float nxx=N[i*3],nyy=N[i*3+1],nzz=N[i*3+2];
            if(mode==0){ x+=nxx*ow; y+=nyy*ow; z+=nzz*ow; }
            sx[k]=(x-cx)*scale+W*0.5f; sy[k]=H*0.5f-(y-cy)*scale; sz[k]=-z;
            nx[k]=nxx;ny[k]=nyy;nz[k]=nzz;
        }
        float area=(sx[1]-sx[0])*(sy[2]-sy[0])-(sx[2]-sx[0])*(sy[1]-sy[0]);
        if(fabsf(area)<1e-8f) continue;
        // screen y points down, so a counter-clockwise (front) triangle has negative area here
        int front = area<0;
        if(mode==0 && flat && flat[t]) continue;   // no outline around flat (mouth) triangles
        if(mode==1 && !front) continue;
        if(mode==0 && front) continue;
        int minx=(int)floorf(fminf(sx[0],fminf(sx[1],sx[2]))),maxx=(int)ceilf(fmaxf(sx[0],fmaxf(sx[1],sx[2])));
        int miny=(int)floorf(fminf(sy[0],fminf(sy[1],sy[2]))),maxy=(int)ceilf(fmaxf(sy[0],fmaxf(sy[1],sy[2])));
        if(minx<0)minx=0; if(miny<0)miny=0; if(maxx>W-1)maxx=W-1; if(maxy>H-1)maxy=H-1;
        float inv=1.0f/area;
        for(int y=miny;y<=maxy;y++) for(int x=minx;x<=maxx;x++){
            float px=x+0.5f,py=y+0.5f;
            float w0=((sx[1]-px)*(sy[2]-py)-(sx[2]-px)*(sy[1]-py))*inv;
            float w1=((sx[2]-px)*(sy[0]-py)-(sx[0]-px)*(sy[2]-py))*inv;
            float w2=1.0f-w0-w1;
            if(w0<-1e-5f||w1<-1e-5f||w2<-1e-5f) continue;
            float z=w0*sz[0]+w1*sz[1]+w2*sz[2]+zbias;
            int p=y*W+x; if(z>=zbuf[p]) continue;
            float r,g,b;
            if(mode==0){ r=ocol[0];g=ocol[1];b=ocol[2]; }
            else{
                float u=w0*uv[t*6+0]+w1*uv[t*6+2]+w2*uv[t*6+4], v=w0*uv[t*6+1]+w1*uv[t*6+3]+w2*uv[t*6+5];
                float n0=w0*nx[0]+w1*nx[1]+w2*nx[2], n1=w0*ny[0]+w1*ny[1]+w2*ny[2], n2=w0*nz[0]+w1*nz[1]+w2*nz[2];
                float nl=sqrtf(n0*n0+n1*n1+n2*n2)+1e-9f; n0/=nl;n1/=nl;n2/=nl;
                float ndl=n0*L[0]+n1*L[1]+n2*L[2];
                float k=ndl*0.5f+0.5f; float a[3],bb[3],s[3];
                samp(&c1,u,v,a); samp(&c2,u,v,bb);
                if(useShadowTex){ samp(&sh,u,v,s); k*=s[0]; }
                float m=(k-(shadeThresh-0.02f))/0.04f; if(m<0)m=0; if(m>1)m=1; if(flat&&flat[t]) m=1.0f;   // hard toon step, one pixel soft
                r=bb[0]+(a[0]-bb[0])*m; g=bb[1]+(a[1]-bb[1])*m; b=bb[2]+(a[2]-bb[2])*m;
                if(flat&&flat[t]==2&&skin){ r=skin[0]; g=skin[1]; b=skin[2]; }
                r*=tint[0]; g*=tint[1]; b*=tint[2];
            }
            if(idbuf&&mode==1) idbuf[p]=t; zbuf[p]=z; rgba[p*4]=r; rgba[p*4+1]=g; rgba[p*4+2]=b; rgba[p*4+3]=1.0f;
        }
    }
}
