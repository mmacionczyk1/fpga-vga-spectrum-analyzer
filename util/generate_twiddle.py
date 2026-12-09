import numpy as np
import os

def hex_u2(x: int, twiddle_width: int) -> str:
    mask = (1 << twiddle_width) - 1
    hex_digits = (twiddle_width + 3)// 4
    return f"{x & mask:0{hex_digits}x}"

def gen_twiddle(N_FFT: int, twiddle_width: int, save_dir: str = "") -> None:
    scale = (1 << (twiddle_width - 1)) - 1
    tw = [np.exp(1j * (-2 * np.pi / N_FFT) * k) for k in range(N_FFT // 2)]
    re_hex = (N_FFT // 2) * [""]
    im_hex = (N_FFT // 2) * [""]

    for (i, r) in enumerate(tw):
        re_hex[i] = hex_u2(round(scale * np.real(r)), twiddle_width)
        im_hex[i] = hex_u2(round(scale * np.imag(r)), twiddle_width)

    if save_dir:
        os.makedirs(save_dir, exist_ok=True)
    re_path = os.path.join(save_dir, "twiddle_re.mem")
    im_path = os.path.join(save_dir, "twiddle_im.mem")

    with open(re_path, "w", encoding="utf-8") as f:
        f.write("\n".join(re_hex))

    with open(im_path, "w", encoding="utf-8") as f:
        f.write("\n".join(im_hex))
    
if __name__ == "__main__":
    gen_twiddle(512, 18, "mem/")