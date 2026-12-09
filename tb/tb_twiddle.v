`timescale 1ns / 1ps

module tb_twiddle;

    localparam integer N_FFT = 512;
    localparam integer TWIDDLE_W = 18;
    localparam integer ROM_LEN = N_FFT / 2;
    localparam integer ADDR_W = $clog2(ROM_LEN);

    reg [ADDR_W-1:0] addr;
    wire signed [TWIDDLE_W-1:0] tw_re;
    wire signed [TWIDDLE_W-1:0] tw_im;

    // tablice oczekiwanych wartosci
    reg signed [TWIDDLE_W-1:0] exp_re [0:ROM_LEN-1];
    reg signed [TWIDDLE_W-1:0] exp_im [0:ROM_LEN-1];

    integer i;
    integer err_cnt;
    integer diff_re;
    integer diff_im;

    real angle;
    real re_scaled;
    real im_scaled;

    localparam real PI = 3.14159265358979323846;
    localparam real SCALE = (1 << (TWIDDLE_W - 1)) - 1;

    twiddle #(
        .N_FFT(N_FFT),
        .TWIDDLE_W (TWIDDLE_W)
    ) dut (
        .addr(addr),
        .tw_re(tw_re),
        .tw_im(tw_im)
    );

    initial begin
        
        for (i = 0; i < ROM_LEN; i = i + 1) begin
            angle = (2.0 * PI * i) / N_FFT;
            re_scaled = $cos(angle) * SCALE;
            im_scaled = -$sin(angle) * SCALE;

            exp_re[i] = $rtoi(re_scaled + 0.5);
            exp_im[i] = $rtoi(im_scaled + 0.5);
        end

        err_cnt = 0;
        addr = {ADDR_W{1'b0}};
        #1;

        $display("=== Test twiddle_rom (N_FFT=%0d, TWIDDLE_W=%0d) ===", N_FFT, TWIDDLE_W);
        $display("ADDR | RE_DEC  IM_DEC  | RE_HEX IM_HEX | STATUS");
        $display("---------------------------------------------------");

        for (i = 0; i < ROM_LEN; i = i + 1) begin
            addr = i[ADDR_W-1:0];
            #5;

            if (^tw_re === 1'bx || ^tw_im === 1'bx) begin
                $display("%4d |   XXXX    XXXX  |  xxxx   xxxx  | FAIL (X/Z)", i);
                err_cnt = err_cnt + 1;
            end else begin
                diff_re = tw_re - exp_re[i];
                diff_im = tw_im - exp_im[i];
                if (diff_re < 0) diff_re = -diff_re;
                if (diff_im < 0) diff_im = -diff_im;

                if (diff_re <= 1 && diff_im <= 1) begin
                    $display("%4d | %7d %7d |   %04h   %04h  | OK",
                             i, tw_re, tw_im, tw_re[15:0], tw_im[15:0]);
                end else begin
                    $display("%4d | %7d %7d |   %04h   %04h  | FAIL (exp %0d, %0d)",
                             i, tw_re, tw_im, tw_re[15:0], tw_im[15:0], exp_re[i], exp_im[i]);
                    err_cnt = err_cnt + 1;
                end
            end
        end

        $display("---------------------------------------------------");
        if (err_cnt == 0)
            $display("RESULT: PASS (wszystkie %0d wpisow zgodne)", ROM_LEN);
        else
            $display("RESULT: FAIL (liczba bledow: %0d)", err_cnt);

        $finish;
    end

endmodule