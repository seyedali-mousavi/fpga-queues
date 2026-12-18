// Equal-capacity FIFO baseline with circular storage and the identical no-ready producer interface.
module output_scheduler #(parameter DEPTH=16) (
    input wire clk, input wire rst, input wire [1:0] policy,
    input wire [15:0] tick, input wire sink_ready,
    input wire in_event, input wire in_urgent,
    input wire [31:0] in_id, input wire [31:0] in_value,
    input wire [15:0] in_deadline,
    output reg out_fire, output reg [31:0] out_id, output reg [31:0] out_value,
    output reg [31:0] seen_count, sent_count, expired_count, full_count
);
    localparam PTR=$clog2(DEPTH);
    reg [79:0] bank[0:DEPTH-1];
    reg [PTR-1:0] rp,wp;
    reg [PTR:0] pending;
    wire [79:0] top=bank[rp];
    wire stale=(pending!=0 && $signed(tick-top[79:64])>0);
    wire send=sink_ready && pending!=0 && !stale;
    wire retire=send || stale;
    wire feasible=in_event && $signed(tick-in_deadline)<=0;
    wire admit=feasible && ((pending<DEPTH) || retire);
    always @(posedge clk) begin
        if (rst) begin
            rp<=0; wp<=0; pending<=0;
            out_fire<=0; out_id<=0; out_value<=0;
            seen_count<=0; sent_count<=0; expired_count<=0; full_count<=0;
        end else begin
            out_fire<=send;
            if(send) begin out_id<=top[63:32]; out_value<=top[31:0]; end
            if(retire) rp<=rp+1'b1;
            if(admit) begin
                bank[wp]<={in_deadline,in_id,in_value};
                wp<=wp+1'b1;
            end
            case ({admit,retire})
                2'b10: pending<=pending+1'b1;
                2'b01: pending<=pending-1'b1;
            endcase
            seen_count<=seen_count + in_event;
            sent_count<=sent_count + send;
            expired_count<=expired_count + {31'd0,stale} + {31'd0,(in_event&&!feasible)};
            full_count<=full_count + (feasible&&!admit);
        end
    end
endmodule
