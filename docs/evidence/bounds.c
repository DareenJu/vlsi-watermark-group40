/* bounds.c - largest value of each signal in the coverage-hole table (report, section 6), over
   every value of S, and every pair (E, D) of the factor unit. */
#include <stdio.h>
int T[]={4096,4032,3970,3908,3848,3788,3729,3672,3615,3559,3503,3449,3396,3343,3291,3240,3190};
int main(){long mc=0,me=0,mn=9999,mt=0,mq=0,mp=0,mr=0,ms=0;
for(int S=0;S<=16320;S++){long d=S>8192?S-8192:8192-S;long q=(d*d)>>14;int i=q>>8;long c=(T[i>16?16:i]*(q&255)+8192)>>14;long e=T[i>16?16:i]-c;if(c>mc)mc=c;if(e>me)me=e;if(e<mn)mn=e;if(d*d>mp)mp=d*d;}
long mxf=(8192*(4096-mn));if(mxf>mp)mp=mxf;
for(long e=mn;e<=me;e++)for(long D=0;D<=8192;D++){long t=(D*(4096-e)+4096)>>13;if(t>mt)mt=t;if(D>2*e){long q=e*8192/D;if(q>mq)mq=q;long r=e;for(int k=0;k<13;k++){long s=2*r;if(s>ms)ms=s;r=s>=D?s-D:s;if(r>mr)mr=r;}}}
printf("corr max %ld, E %ld..%ld, t max %ld, quotient max %ld, product max %ld (2^26=%d), rem max %ld shifted max %ld\nalg1 total max %ld (2^28=%d)\n",mc,mn,me,mt,mq,mp,1<<26,mr,ms,255L*255*3377+(255L<<17)+65536,1<<28);}
