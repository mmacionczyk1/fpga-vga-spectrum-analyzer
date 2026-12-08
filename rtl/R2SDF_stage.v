`timescale 1ns / 1ps


module R2SDF_stage #(
    parameter DATA_W = 16,
    parameter TWIDDLE_W = 16,
    parameter DELAY_LEN = 4,
    parameter BF2_LATENCY = 3
)
(
    input wire clk,
    input wire rst_n,
    input wire valid_in,
    input wire signed [DATA_W-1:0] x_re_in,
    input wire signed [DATA_W-1:0] x_im_in,
    input wire signed [TWIDDLE_W-1:0] tw_re,
    input wire signed [TWIDDLE_W-1:0] tw_im,
    output reg signed [DATA_W-1:0] y_re_out,
    output reg signed [DATA_W-1:0] y_im_out,
    output reg valid_out
);
    localparam CNT_W = (DELAY_LEN <= 1) ? 2 : $clog2(2 * DELAY_LEN);

    // licznik czy pierwsza czy druga polowa
    reg [CNT_W-1:0] cnt;
    wire phase_bf2 = (cnt >= DELAY_LEN);
    wire bf2_fire = valid_in && phase_bf2;

    always @(posedge clk) begin
        if (!rst_n) begin
            cnt <= {CNT_W{1'b0}};
        end else if (valid_in) begin
            if (cnt == (2 * DELAY_LEN - 1))
                cnt <= {CNT_W{1'b0}};
            else
                cnt <= cnt + 1'b1;
        end
    end 

    // fifo wejsciowe - opoznienie
    reg signed [DATA_W-1:0] in_delay_re [0:DELAY_LEN-1];
    reg signed [DATA_W-1:0] in_delay_im [0:DELAY_LEN-1];

    wire signed [DATA_W-1:0] x0_re = in_delay_re[DELAY_LEN-1];
    wire signed [DATA_W-1:0] x0_im = in_delay_im[DELAY_LEN-1];

    // zapis do fifo
    integer i;
    always @(posedge clk) begin
        if(!rst_n) begin
            for (i = 0; i < DELAY_LEN; i = i + 1) begin
                    in_delay_re[i] <= {DATA_W{1'b0}};
                    in_delay_im[i] <= {DATA_W{1'b0}};
                end
        end else if (valid_in) begin
            if (DELAY_LEN > 1) begin
                for (i = DELAY_LEN - 1; i > 0; i = i - 1) begin
                    in_delay_re[i] <= in_delay_re[i-1];
                    in_delay_im[i] <= in_delay_im[i-1];
                end
            end
            in_delay_re[0] <= x_re_in;
            in_delay_im[0] <= x_im_in;
    end
    end

    // wyjscia z butterfly
    wire signed [DATA_W-1:0] bf2_y0_re;
    wire signed [DATA_W-1:0] bf2_y0_im;
    wire signed [DATA_W-1:0] bf2_y1_re;
    wire signed [DATA_W-1:0] bf2_y1_im;
    wire bf2_valid_out;

    BF2 #(
        .DATA_W(DATA_W),
        .TWIDDLE_W(TWIDDLE_W)
        ) u_bf2 (
            .clk(clk),
            .rst_n(rst_n),
            .valid_in(bf2_fire),
            .x0_re(x0_re),
            .x0_im(x0_im),
            .x1_re(x_re_in),
            .x1_im(x_im_in),
            .tw_re(tw_re),
            .tw_im(tw_im),
            .y0_re(bf2_y0_re),
            .y0_im(bf2_y0_im),
            .y1_re(bf2_y1_re),
            .y1_im(bf2_y1_im),
            .valid_out(bf2_valid_out)
        );

    

    // fifo / opoznienie danych do taktow liczenia butterfly
    localparam FB_DEPTH = DELAY_LEN + BF2_LATENCY + 1;
    localparam FB_PTR_W = $clog2(FB_DEPTH + 1);
    reg signed [DATA_W-1:0] fb_fifo_re [0:FB_DEPTH-1];
    reg signed [DATA_W-1:0] fb_fifo_im [0:FB_DEPTH-1];
    reg [FB_PTR_W-1:0] fb_wr_ptr;
    reg [FB_PTR_W-1:0] fb_rd_ptr;
    reg [FB_PTR_W-1:0] fb_count;

    reg [BF2_LATENCY-1:0] phase0_out_sr;

    always @(posedge clk) begin
        if (!rst_n) begin
            phase0_out_sr <= {BF2_LATENCY{1'b0}};
        end else begin
            phase0_out_sr <= {phase0_out_sr[BF2_LATENCY-2:0], (valid_in && !phase_bf2)};
        end
    end

    wire fb_push = bf2_valid_out;
    wire fb_pop = (!bf2_valid_out) && phase0_out_sr[BF2_LATENCY-1] && (fb_count > 0);

    always @(posedge clk) begin
        if (!rst_n) begin
            fb_wr_ptr <= {FB_PTR_W{1'b0}};
            fb_rd_ptr <= {FB_PTR_W{1'b0}};
            fb_count  <= {FB_PTR_W{1'b0}};
        end else begin
            if (fb_push) begin
                fb_fifo_re[fb_wr_ptr] <= bf2_y1_re;
                fb_fifo_im[fb_wr_ptr] <= bf2_y1_im;
                fb_wr_ptr <= (fb_wr_ptr == FB_DEPTH - 1) ? {FB_PTR_W{1'b0}} : (fb_wr_ptr + 1'b1);
            end

            if (fb_pop) begin
                fb_rd_ptr <= (fb_rd_ptr == FB_DEPTH - 1) ? {FB_PTR_W{1'b0}} : (fb_rd_ptr + 1'b1);
            end

            case ({fb_push, fb_pop})
                2'b10:   fb_count <= fb_count + 1'b1;
                2'b01:   fb_count <= fb_count - 1'b1;
                default: fb_count <= fb_count;
            endcase
        end
    end

    // multiplexer wyjsciowy 
    always @(posedge clk) begin
        if (!rst_n) begin
            valid_out <= 1'b0;
            y_re_out <= {DATA_W{1'b0}};
            y_im_out <= {DATA_W{1'b0}};
        end else if (bf2_valid_out) begin
            valid_out <= 1'b1;
            y_re_out <= bf2_y0_re;
            y_im_out <= bf2_y0_im;
        end else if (fb_pop) begin
           valid_out <= 1'b1;
            y_re_out <= fb_fifo_re[fb_rd_ptr];
            y_im_out <= fb_fifo_im[fb_rd_ptr];
        end else begin
            valid_out <= 1'b0;
        end
    end


endmodule




