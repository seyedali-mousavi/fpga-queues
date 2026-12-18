// EDF16, systolic sorted queue. Cells hold {deadline, payload slot}, ascending by deadline; payload lives in LUTRAM.
// One removal (expired head OR publish) and one insertion per cycle; every cell chooses among
// hold / shift-left / shift-right / new, so no variable barrel shifter and no 16-way tree.
// An expired head blocks publication that cycle (same convention as the FIFO. A different bank may serve in the banked design).
// Valid while live deadlines span less than half of the 16-bit tick range.
module output_scheduler #(parameter N=16) (
    input wire clk, input wire rst, input wire [1:0] policy,
    input wire [15:0] tick, input wire sink_ready,
    input wire in_event, input wire in_urgent,
    input wire [31:0] in_id, input wire [31:0] in_value,
    input wire [15:0] in_deadline,
    output reg out_fire, output reg [31:0] out_id, output reg [31:0] out_value,
    output reg [31:0] seen_count, sent_count, expired_count, full_count
);
    reg [15:0] dl [0:N-1];
    reg [3:0]  ix [0:N-1];
    reg [N-1:0] valid, freebm;
    (* ram_style = "distributed" *) reg [63:0] payload [0:N-1];

    wire [15:0] late0 = tick - dl[0];
    wire exp0 = valid[0] && (late0 != 0) && !late0[15];
    wire send = sink_ready && valid[0] && !exp0;
    wire rem = exp0 || send;
    wire [15:0] offer_late = tick - in_deadline;
    wire feasible = in_event && !((offer_late != 0) && !offer_late[15]);
    wire admit = feasible && (rem || (|freebm));

    reg [3:0] fslot; integer k;
    always @* begin fslot = 0; for (k = N-1; k >= 0; k = k-1) if (freebm[k]) fslot = k; end
    wire [3:0] nslot = rem ? ix[0] : fslot;

    reg [N-1:0] le, lt;
    reg [15:0] dif;
    integer i;
    always @* begin
        for (i = 0; i < N; i = i + 1) begin
            dif = in_deadline - dl[i];
            le[i] = valid[i] && !dif[15];
        end
        for (i = 0; i < N; i = i + 1)
            lt[i] = rem ? ((i + 1 < N) ? le[(i + 1 < N) ? i + 1 : i] : 1'b0) : le[i];
    end

    always @(posedge clk) begin
        if (rst) begin
            valid <= 0; freebm <= {N{1'b1}}; out_fire <= 0; out_id <= 0; out_value <= 0;
            seen_count <= 0; sent_count <= 0; expired_count <= 0; full_count <= 0;
        end else begin
            out_fire <= send;
            if (send) {out_id, out_value} <= payload[ix[0]];
            if (admit) payload[nslot] <= {in_id, in_value};
            for (i = 0; i < N; i = i + 1) begin
                if (admit && !lt[i] && (i == 0 || lt[(i == 0) ? 0 : i-1])) begin
                    valid[i] <= 1'b1; dl[i] <= in_deadline; ix[i] <= nslot;
                end else if (admit && !lt[i]) begin  // right of the insertion point
                    valid[i] <= rem ? valid[i] : valid[i-1];
                    dl[i] <= rem ? dl[i] : dl[i-1]; ix[i] <= rem ? ix[i] : ix[i-1];
                end else begin                        // left of it, or no insertion
                    valid[i] <= (rem && i + 1 < N) ? valid[(i + 1 < N) ? i + 1 : i] : (rem ? 1'b0 : valid[i]);
                    dl[i] <= rem ? ((i + 1 < N) ? dl[(i + 1 < N) ? i + 1 : i] : dl[i]) : dl[i];
                    ix[i] <= rem ? ((i + 1 < N) ? ix[(i + 1 < N) ? i + 1 : i] : ix[i]) : ix[i];
                end
            end
            freebm <= (freebm | (rem ? (16'd1 << ix[0]) : 16'd0)) & ~(admit ? (16'd1 << nslot) : 16'd0);
            seen_count <= seen_count + in_event;
            sent_count <= sent_count + send;
            expired_count <= expired_count + exp0 + (in_event && !feasible);
            full_count <= full_count + (feasible && !admit);
        end
    end
endmodule
