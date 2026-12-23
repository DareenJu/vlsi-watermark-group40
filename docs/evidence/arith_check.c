/* arith_check.c - the fixed-point arithmetic of the RTL against the exact rule (golden formulas).
   Algorithm 1: every input (256 x 256 x 256). Algorithm 2: 300 million random pixels. */
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
#include "lut.h"   /* made by run.sh from rtl/wm_alg1_f.sv */
static int T[]={4096,4032,3970,3908,3848,3788,3729,3672,3615,3559,3503,3449,3396,3343,3291,3240,3190};
static int rc(long double v){long double r=floorl(v+0.5L);return r>255?255:(int)r;}
int main(){ long n=0,h[4]={0}; 
 for(int I=0;I<256;I++){long double f=I>2.2583?powl(I,2.0L/3)/6.0976L:I/903.3L; for(int W=0;W<256;W++)for(int a=0;a<256;a++){int e=rc(I+(a/256.0L)*W*f);long tot=(long)a*W*LUT[I]+((long)I<<17)+65536;tot>>=17;int g=tot>255?255:tot;int d=abs(g-e);h[d>3?3:d]++;}}
 printf("alg1 exhaustive (16.8M): diff0 %ld diff1 %ld diff2 %ld more %ld\n",h[0],h[1],h[2],h[3]);
 long k[4]={0}; srand(7); int mxd=0;
 for(long it=0;it<300000000;it++){ static unsigned long s=88172645463325252UL; 
  #define R (s^=s<<13,s^=s>>7,s^=s<<17,s)
  static int S,Dv,G,am,aM,bm,bM,th,ak,bk;static long double rak,rbk;
  if(it%16==0){ int typ=R%4; S=R%16321; /*feasible D: |S-8192|<=D<=8192*/ int lo=abs(S-8192); Dv=typ==0?lo:typ==1?8192-(R%200):lo+R%(8193-lo); if(Dv<lo)Dv=lo; if(Dv>8192)Dv=8192; G=R%16066; int x=R%256,y=R%256;am=x<y?x:y;aM=x<y?y:x;x=R%256;y=R%256;bm=x<y?x:y;bM=x<y?y:x;th=R%256; if(typ==2){am=0;aM=255;bm=0;bM=255;th=255;}
   long d=S>=8192?S-8192:8192-S; long q=(d*d)>>14; int i=q>>8; if(i>16)i=16; int e=T[i]-(int)(((long)T[i]*(q&255)+8192)>>14);
   int edge=(G>>6)>th; int one=Dv<=2*e; int t=((long)Dv*(4096-e)+4096)>>13; int r=(!edge&&!one)?(int)(((long)e<<13)/Dv):4096;
   if(edge){ak=am<<4;bk=bM<<4;}else{ak=(am<<4)+(((long)(aM-am)*r+128)>>8);bk=(bm<<4)+(((long)(bM-bm)*t+128)>>8);}
   long double mu=S/16384.0L,sg=2*Dv/16384.0L,E=expl(-(mu-.5L)*(mu-.5L)),RR=sg<=E?1:E/sg; if(edge){rak=am/256.0L;rbk=bM/256.0L;}else{rak=(am+(aM-am)*RR)/256;rbk=(bm+(bM-bm)*sg*(1-E))/256;}}
  int I=R%256,W=R%256; if(it%5==0){I=255;W=255;} int e=rc(rak*I+rbk*W); long tot=(long)ak*I+(long)bk*W+2048; tot>>=12;int g=tot>255?255:tot;int df=abs(g-e);k[df>3?3:df]++;}
 printf("alg2 random (300M pixels): diff0 %ld diff1 %ld diff2 %ld more %ld\n",k[0],k[1],k[2],k[3]);}
