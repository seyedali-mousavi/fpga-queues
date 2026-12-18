module two_bank_core(
    input wire clk, rst,
    input wire [15:0] tick,
    input wire sink_ready, offer, offer_class,
    input wire [31:0] offer_id, offer_data,
    input wire [15:0] offer_deadline,
    output wire publish, publish_class, expired_offer, dropped_offer,
    output wire [31:0] publish_id, publish_data,
    output wire [1:0] expire_heads, expire_classes,
    output wire [4:0] occupancy
);
    reg [2:0] head [0:1], tail [0:1];
    reg [3:0] used [0:1];
    reg [15:0] deadlines [0:1][0:7];
    (* ram_style = "distributed" *) reg [63:0] payloads [0:15];
    reg [23:0] ages [0:1][0:7];
    reg classes [0:1][0:7];
    reg [23:0] next_age;

    wire [1:0] eligible, room, sent, admit;
    wire [23:0] age_difference = ages[0][head[0]] - ages[1][head[1]];
    wire selected = eligible[1] && (!eligible[0] || !age_difference[23]);
    assign publish = sink_ready && (|eligible) && !rst;
    assign {publish_id, publish_data} = payloads[{selected, head[selected]}];
    assign publish_class = classes[selected][head[selected]];
    assign occupancy = {1'b0, used[0]} + {1'b0, used[1]};

    wire [15:0] slack = offer_deadline - tick;
    wire preferred = slack > 16'd64;
    wire target = room[preferred] ? preferred : !preferred;
    assign expired_offer = offer && slack[15] && !rst;
    assign dropped_offer = offer && !expired_offer && !(|room) && !rst;

    for (genvar bank = 0; bank < 2; bank = bank+1) begin : lanes
        localparam BANK = bank != 0;
        wire [15:0] lateness = tick - deadlines[bank][head[bank]];
        assign expire_heads[bank] = (used[bank] != 0) && (lateness != 0) && !lateness[15] && !rst;
        assign expire_classes[bank] = classes[bank][head[bank]];
        assign eligible[bank] = (used[bank] != 0) && !expire_heads[bank];
        assign sent[bank] = publish && (selected == BANK);
        assign room[bank] = (used[bank] != 8) || sent[bank];
        assign admit[bank] = offer && !expired_offer && room[bank] && (target == BANK) && !rst;
        wire retire = expire_heads[bank] || sent[bank];
        always @(posedge clk) begin
            if (rst) begin
                head[bank] <= 0;
                tail[bank] <= 0;
                used[bank] <= 0;
            end else begin
                if (retire) head[bank] <= head[bank] + 1'b1;
                if (admit[bank]) begin
                    tail[bank] <= tail[bank] + 1'b1;
                    deadlines[bank][tail[bank]] <= offer_deadline;
                    ages[bank][tail[bank]] <= next_age;
                    classes[bank][tail[bank]] <= offer_class;
                end
                case ({admit[bank], retire})
                    2'b10: used[bank] <= used[bank] + 1'b1;
                    2'b01: used[bank] <= used[bank] - 1'b1;
                    default: used[bank] <= used[bank];
                endcase
            end
        end
    end

    // Modular ordering assumes fewer than 2^23 arrivals while a head remains live.
    always @(posedge clk) begin
        if (|admit) payloads[{target, tail[target]}] <= {offer_id, offer_data};
        if (rst) next_age <= 0;
        else if (offer) next_age <= next_age + 1'b1;
    end
endmodule




module output_scheduler (
    input wire clk, rst,
    input wire [1:0] policy,
    input wire [15:0] tick,
    input wire sink_ready, in_event, in_urgent,
    input wire [31:0] in_id, in_value,
    input wire [15:0] in_deadline,
    output reg out_fire,
    output reg [31:0] out_id, out_value,
    output reg [31:0] seen_count, sent_count, expired_count, full_count
);
    wire publish, expired_offer, dropped_offer;
    wire [1:0] expired_heads;
    wire [31:0] publish_id, publish_data;
    two_bank_core scheduler (
        .clk(clk), .rst(rst), .tick(tick), .sink_ready(sink_ready),
        .offer(in_event), .offer_class(in_urgent), .offer_id(in_id),
        .offer_data(in_value), .offer_deadline(in_deadline), .publish(publish),
        .publish_class(), .expired_offer(expired_offer), .dropped_offer(dropped_offer),
        .publish_id(publish_id), .publish_data(publish_data), .expire_heads(expired_heads),
        .expire_classes(), .occupancy()
    );
    always @(posedge clk) begin
        if (rst) begin
            out_fire <= 0;
            out_id <= 0;
            out_value <= 0;
            seen_count <= 0;
            sent_count <= 0;
            expired_count <= 0;
            full_count <= 0;
        end else begin
            out_fire <= publish;
            if (publish) begin
                out_id <= publish_id;
                out_value <= publish_data;
                sent_count <= sent_count + 1'b1;
            end
            seen_count <= seen_count + {31'd0,in_event};
            expired_count <= expired_count + {31'd0,expired_heads[0]}
                            + {31'd0,expired_heads[1]} + {31'd0,expired_offer};
            full_count <= full_count + {31'd0,dropped_offer};
        end
    end
endmodule
