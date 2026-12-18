`timescale 1ns/1ps
// Queue ports only. Payloads are synthetic. Each line in departures contains an edge and an ID.
module transport_tb;
  reg clk=0, rst=1, ready_i=0, offer_i=0, urgent=0;
  reg [31:0] id, data;
  reg [15:0] due,tick;
  wire out_fire;
  wire [31:0] out_id,out_value,seen,sent,expired,full;
  output_scheduler dut(clk,rst,2'd1,tick,ready_i,offer_i,urgent,id,data,due,
                       out_fire,out_id,out_value,seen,sent,expired,full);
  integer st,arr,dep,k,units,phase,limit,got,req,ex,ov,rc,c,d,seqno,u,tx,tag;
  reg [31:0] salt=32'h5ac3197e;
  initial begin
    st=$fopen("runs.txt","r"); arr=$fopen("events.txt","r"); dep=$fopen("sends.txt","r");
    if (st==0 || arr==0 || dep==0) $fatal(1,"missing vector");
    for(k=0;k<10;k=k+1) begin
      rc=$fscanf(st,"%d %d %d %d %d %d\n",units,phase,limit,req,ex,ov);
      if(rc!=6) $fatal(1,"run line");
      rst=1; ready_i=0; offer_i=0; #5 clk=1; #5 clk=0; rst=0;
      rc=$fscanf(arr,"%d %d %d %d\n",c,seqno,d,u);
      if(rc!=4) $fatal(1,"arrivals");
      rc=$fscanf(dep,"%d %d\n",tx,tag);
      if(rc!=2) $fatal(1,"departures");
      got=0;
      for(integer t=0;t<=limit;t=t+1) begin
        tick=(65480+t/100)&65535;
        ready_i=((phase+t)%17200 >= units);
        offer_i=(t==c); urgent=u; id=seqno; data=id^salt; due=(65480+d)&65535;
        #5 clk=1; #5 clk=0;
        if(out_fire!==(tx==t)) $fatal(1,"edge mismatch run %0d t %0d expected %0d",k,t,tx);
        if(out_fire) begin
          if(out_id!==tag || out_value!==(tag^salt)) $fatal(1,"ID or payload mismatch");
          rc=$fscanf(dep,"%d %d\n",tx,tag);
          if(rc!=2) $fatal(1,"departure line");
        end
        if(offer_i) begin
          got=got+1;
          rc=$fscanf(arr,"%d %d %d %d\n",c,seqno,d,u);
          if(rc!=4) $fatal(1,"arrival line");
        end
      end
      if(got!=924 || seen!==924 || c!=-1 || tx!=-1 || sent!==req || expired!==ex || full!==ov)
         $fatal(1,"accounting mismatch");
      $display("EDGE_MATCH %0d %0d %0d %0d",k,sent,expired,full);
    end
    $display("TRANSPORT_PASS"); $finish;
  end
endmodule
