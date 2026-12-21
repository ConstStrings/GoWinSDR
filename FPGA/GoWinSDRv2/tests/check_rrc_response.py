"""Check checked-in RRC constants against analytic alpha=.25/span=6/sps=4 design.
No scipy/MATLAB or regenerated vendor IP needed. NumPy is used for reference only.
"""
import json
import re
from pathlib import Path
import numpy as np


def main():
    root = Path(__file__).resolve().parents[3]
    coeff = np.loadtxt(root/'Matlab/filter_coef_plain.txt', dtype=np.int64)
    if coeff.shape != (25,):
        raise AssertionError('expected 25 taps')
    source = (Path(__file__).resolve().parents[1]/'src/rf_rrc_filter.v').read_text(encoding='utf-8')
    entries = re.findall(r"(\d+): coefficient = (-?)16'sd(\d+);", source)
    half = np.array([(-1 if sign else 1)*int(mag) for _,sign,mag in entries])
    rtl = np.r_[half, half[-2::-1]]
    np.testing.assert_array_equal(coeff, rtl)
    alpha = .25
    t = np.arange(-12,13)/4
    h = np.zeros_like(t)
    for n,tn in enumerate(t):
        if tn == 0:
            h[n] = 1+alpha*(4/np.pi-1)
        elif abs(tn) == 1/(4*alpha):
            h[n] = alpha/np.sqrt(2)*((1+2/np.pi)*np.sin(np.pi/(4*alpha))+
                (1-2/np.pi)*np.cos(np.pi/(4*alpha)))
        else:
            h[n] = (np.sin(np.pi*tn*(1-alpha))+4*alpha*tn*np.cos(np.pi*tn*(1+alpha)))/(
                np.pi*tn*(1-(4*alpha*tn)**2))
    h /= np.linalg.norm(h)
    np.testing.assert_array_equal(coeff, np.rint(h*32767).astype(np.int64))
    fixed = coeff/32768
    pair = np.convolve(fixed,fixed)
    symbol_taps = pair[::4]
    isi = np.delete(symbol_taps, len(symbol_taps)//2)
    bounds=[1448*np.abs(fixed[p::4]).sum() for p in range(4)]
    result=dict(taps=25,alpha=.25,span_symbols=6,sps=4,coefficient_fraction_bits=15,
        energy=float(fixed@fixed),dc_gain=float(fixed.sum()),
        tx_max_per_component_by_phase=bounds,
        pair_symbol_peak=float(pair[24]),pair_max_offcentre_symbol=float(np.abs(isi).max()),
        ideal_sampled_isi_rms_relative=float(np.linalg.norm(isi)/pair[24]),
        theoretical_random_tx_power_ratio_to_rectangular=float((fixed@fixed)/4),
        nominal_two_sided_bandwidth_hz=7680000*(1+.25))
    assert max(bounds)<2047
    print(json.dumps(result,indent=2))
    print('PASS RRC coefficients match analytic design and RTL, 4-sps TX peak bound < 2047')


if __name__ == '__main__':
    main()
