`timescale 1ns / 1ps

module FFT_core #(
    parameter integer N_SAMPLES_FFT = 32,
    parameter integer DATA_W = 16,
    parameter integer TWIDDLE_W = 18,
    parameter integer BF2_LATENCY = 3
)(
    input wire clk,
    input wire rst_n,
    input wire valid_in,
    input wire signed [DATA_W-1:0] x_re_in,
    input wire signed [DATA_W-1:0] x_im_in,
    output wire valid_out,
    output wire signed [DATA_W-1:0] y_re_out,
    output wire signed [DATA_W-1:0] y_im_out
);

    localparam integer N_STAGES = $clog2(N_SAMPLES_FFT);
    localparam integer ADDR_W = $clog2(N_SAMPLES_FFT / 2);

    wire st_valid [0:N_STAGES];
    wire signed [DATA_W-1:0] st_re [0:N_STAGES];
    wire signed [DATA_W-1:0] st_im [0:N_STAGES];

    assign st_valid[0] = valid_in;
    assign st_re[0] = x_re_in;
    assign st_im[0] = x_im_in;


    // generacja i polaczenie modulow R2SDF z odpowiednimi delay i twiddle
    genvar s;
    generate
        for (s = 0; s < N_STAGES; s = s + 1) begin : gen_stage
            localparam integer DELAY = (N_SAMPLES_FFT >> (s + 1));
            localparam integer CNT_W = (DELAY > 1) ? $clog2(DELAY * 2) : 1;

            reg [CNT_W-1:0] stage_cnt;
            wire [ADDR_W-1:0] tw_addr;
            wire [ADDR_W-1:0] tw_addr_d;
            wire signed [TWIDDLE_W-1:0] tw_re_w;
            wire signed [TWIDDLE_W-1:0] tw_im_w;

            // licznik probek wchodzacych do stopnia
            always @(posedge clk) begin
                if (!rst_n) begin
                    stage_cnt <= {CNT_W{1'b0}};
                end else if (st_valid[s]) begin
                    stage_cnt <= stage_cnt + 1'b1;
                end
            end

            // adres twiddle
            if (DELAY > 1) begin : gen_addr
                wire [CNT_W-2:0] local_n = stage_cnt[CNT_W-2:0];
                assign tw_addr = {{(ADDR_W > CNT_W-1 ? ADDR_W-(CNT_W-1) : 0){1'b0}}, local_n} << s;
            end else begin : gen_addr_last
                assign tw_addr = {ADDR_W{1'b0}};
            end

            assign tw_addr_d = tw_addr;

            // odczyt wspolczynnikow twiddle
            twiddle #(
                .N_FFT(N_SAMPLES_FFT),
                .TWIDDLE_W (TWIDDLE_W)
            ) u_twiddle (
                .addr(tw_addr_d),
                .tw_re(tw_re_w),
                .tw_im(tw_im_w)
            );

            // stopien R2SDF
            R2SDF_stage #(
                .DATA_W (DATA_W),
                .TWIDDLE_W (TWIDDLE_W),
                .DELAY_LEN(DELAY)
            ) u_stage (
                .clk(clk),
                .rst_n(rst_n),
                .valid_in(st_valid[s]),
                .x_re_in(st_re[s]),
                .x_im_in(st_im[s]),
                .tw_re(tw_re_w),
                .tw_im(tw_im_w),
                .valid_out(st_valid[s+1]),
                .y_re_out(st_re[s+1]),
                .y_im_out(st_im[s+1])
            );
        end
    endgenerate

    assign valid_out = st_valid[N_STAGES];
    assign y_re_out = st_re[N_STAGES];
    assign y_im_out = st_im[N_STAGES];

endmodule