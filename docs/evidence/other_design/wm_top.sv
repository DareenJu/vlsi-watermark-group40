// other_design/wm_top.sv - used only to test the testbench: a design that must PASS.
// A different, spec-correct wm_top (behavioural): one read at a time, blocks bottom-up, pixels in
// reverse order, every pixel of algorithm 2 read twice and the first one three times, long
// computations, cfg_err after 2 cycles, done 16 cycles after the last write.
module wm_top (input logic clk, rst_n, start, mode, input logic [5:0] blk_w, blk_h,
 input logic [7:0] alpha_i, alpha_min, alpha_max, beta_min, beta_max, edge_thr,
 output logic busy, done, cfg_err, rd_req, output logic [15:0] rd_addr, input logic rd_gnt, rd_valid,
 input logic [7:0] rd_host, rd_wm, output logic wr_req, output logic [15:0] wr_addr,
 output logic [7:0] wr_data, input logic wr_gnt);
`ifndef GAP
 `define GAP 300
`endif
 typedef enum {I,RQ,RV,CALC,NXT,WR,FIN} st_t; st_t s;
 logic e1; logic m; int bw,bh,ai,an,ax,bn,bx_,th, blk, px, pass, c; int H[64], Wm[64]; real ak,bk;
 function automatic int adr(int b,int p); return ((b/bw)*8+p/8)*bw*8+(b%bw)*8+p%8; endfunction
 function automatic logic [7:0] rc(real v); real r=$floor(v+0.5); return r>255.0?8'd255:8'(int'(r)); endfunction
 function automatic int ab(int v); return v<0?-v:v; endfunction
 task automatic factors(); int S,D,G; real mu,sg,q,E,R; S=0;D=0;G=0;
  for(int p=0;p<64;p++) begin int gh,gv; gh=p%8?ab(H[p]-H[p-1]):0; gv=p/8?ab(H[p]-H[p-8]):0; S+=H[p];D+=ab(H[p]-128);G+=gh>gv?gh:gv; end
  mu=S/16384.0; sg=D/8192.0; q=(mu-0.5)*(mu-0.5); E=$exp(-q); R=sg<=E?1.0:E/sg;
  if(G/64>th) begin ak<=an/256.0; bk<=bx_/256.0; end else begin ak<=(an+(ax-an)*R)/256.0; bk<=(bn+(bx_-bn)*sg*(1.0-E))/256.0; end
 endtask
 function automatic real f(real x); return x>2.2583?$pow(x,2.0/3.0)/6.0976:x/903.3; endfunction
 wire legal = blk_w>=1&&blk_w<=32&&blk_h>=1&&blk_h<=32&&alpha_min<=alpha_max&&beta_min<=beta_max;
 always_ff @(posedge clk or negedge rst_n) if(!rst_n) begin
  s<=I; {busy,done,cfg_err,rd_req,rd_addr,wr_req,wr_addr,wr_data,e1}<='0; end
 else begin done<=0; e1<=start&&!busy&&!legal; cfg_err<=e1;
  case(s)
  I: if(start&&!busy&&legal) begin busy<=1; m<=mode; bw<=blk_w; bh<=blk_h; ai<=alpha_i; an<=alpha_min; ax<=alpha_max; bn<=beta_min; bx_<=beta_max; th<=edge_thr;
      blk<=blk_w*blk_h-1; px<=63; pass<=0; c<=0; s<=RQ; end
  RQ: if(rd_req&&rd_gnt) begin rd_req<=0; s<=RV; end else begin rd_req<=1; rd_addr<=16'(adr(blk,px)); end
  RV: if(rd_valid) begin H[px]<=rd_host; Wm[px]<=rd_wm;
      if(px==63&&pass==0) begin pass<=1; s<=RQ; end
      else if(m&&px!=0) begin px<=px-1; s<=RQ; end else begin c<=0; s<=CALC; end end
  CALC: begin c<=c+1; if(c==0&&m) factors(); if(c>=(m?`GAP:3)) begin px<=m?63:px; s<=NXT; end end
  NXT: begin wr_req<=1; wr_addr<=16'(adr(blk,px)); wr_data<=m?rc(ak*H[px]+bk*Wm[px]):rc(H[px]+ai/256.0*Wm[px]*f(H[px])); s<=WR; end
  WR: if(wr_gnt) begin wr_req<=0;
      if(px!=0) begin px<=px-1; s<=m?NXT:RQ; end
      else if(blk!=0) begin blk<=blk-1; px<=63; pass<=0; s<=RQ; end else begin c<=0; s<=FIN; end end
  FIN: begin c<=c+1; if(c==14) done<=1; if(c==15) begin busy<=0; s<=I; end end
  endcase end
endmodule
