`timescale 1ns / 1ps


module BF2 #(
    parameter DATA_W = 16,
    parameter TWIDDLE_W = 16
)(
    input wire clk,
    input wire rst_n,
    input wire valid_in,
    input wire signed [DATA_W-1:0] x0_re,
    input wire signed [DATA_W-1:0] x0_im,
    input wire signed [DATA_W-1:0] x1_re,
    input wire signed [DATA_W-1:0] x1_im,
    input wire signed [TWIDDLE_W-1:0] tw_re,
    input wire signed [TWIDDLE_W-1:0] tw_im,
    output reg signed [DATA_W-1:0] y0_re,
    output reg signed [DATA_W-1:0] y0_im,
    output reg signed [DATA_W-1:0] y1_re,
    output reg signed [DATA_W-1:0] y1_im,
    output reg valid_out
);
    localparam PROD_W = (DATA_W + 1) + (TWIDDLE_W + 1);

    reg valid_d1; 
    reg valid_d2;

    reg signed [DATA_W:0] sum_re;
    reg signed [DATA_W:0] sum_im;
    reg signed [DATA_W:0] diff_re;
    reg signed [DATA_W:0] diff_im;
    reg signed [TWIDDLE_W-1:0] tw_re_d1;
    reg signed [TWIDDLE_W-1:0] tw_im_d1;

    // suma / roznica; delay twiddle
    always @(posedge clk) begin
        if (!rst_n) begin
            valid_d1 <= 0;
        end else begin
            valid_d1 <= valid_in;
        end

        sum_re <= x0_re + x1_re;
        sum_im <= x0_im + x1_im;
        diff_re <= x0_re - x1_re;
        diff_im <= x0_im - x1_im;
        tw_re_d1 <= tw_re;
        tw_im_d1 <= tw_im;
    end

    reg signed [PROD_W-1:0] p_ii;
    reg signed [PROD_W-1:0] p_rr;
    reg signed [PROD_W-1:0] p_ir;
    reg signed [PROD_W-1:0] p_ri;
    reg signed [DATA_W:0] sum_re_d2;
    reg signed [DATA_W:0] sum_im_d2;

    // mnozenie przez twiddle; delay sumy
    always @(posedge clk) begin
        if (!rst_n) begin
            valid_d2 <= 0;
        end else begin
            valid_d2 <= valid_d1;
        end

        p_rr <= diff_re * tw_re_d1;
        p_ii <= diff_im * tw_im_d1;
        p_ri <= diff_re * tw_im_d1;
        p_ir <= diff_im * tw_re_d1;   
        sum_re_d2 <= sum_re;
        sum_im_d2 <= sum_im;
    end

    // dzielenie / 2; przesunięcie czesci ulamkowej z twiddle
    always @(posedge clk) begin
        if (!rst_n) begin
            valid_out <= 0;
        end else begin
            valid_out <= valid_d2;
        end

        y0_re <= sum_re_d2 >>> 1;   // mozna poprawic do zaokraglenia a nie ucinania i dodac kontrole nasycenia 
        y0_im <= sum_im_d2 >>> 1;
        y1_re <= ((p_rr - p_ii) >>> (TWIDDLE_W - 1)) >>> 1;
        y1_im <= ((p_ir + p_ri) >>> (TWIDDLE_W - 1)) >>> 1;
    end


endmodule