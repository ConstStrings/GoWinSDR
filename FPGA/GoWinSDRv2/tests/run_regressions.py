"""Isolated RTL regressions using Vivado xsim; vendor IP has behavioral models.

python tests/run_regressions.py --vivado-bin D:/Program/Vivado22/Vivado/2022.2/bin
Outputs/logs are kept in a new temporary directory, never in the FPGA project.
"""
import argparse
import os
import re
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--vivado-bin', default=os.environ.get('VIVADO_BIN'))
    parser.add_argument('--costas', action='store_true', help='enable carrier recovery in isolated RF source copies')
    parser.add_argument('--rrc', action='store_true', help='enable TX/RX pulse filters in isolated RF source copies')
    parser.add_argument('--only', choices=['interpolate', 'credit', 'tx', 'ddr', 'loopback', 'system', 'ethernet', 'differential', 'costas', 'rrc'])
    parser.add_argument('--work', help='empty output directory; defaults to a temporary directory')
    args = parser.parse_args()
    if not args.vivado_bin:
        parser.error('specify --vivado-bin or VIVADO_BIN')
    binpath = Path(args.vivado_bin)
    tests = Path(__file__).resolve().parent
    src = tests.parent / 'src'
    rf = [tests/'tb_tx_stream.sv', tests/'tb_interpolate.sv'] + [src/(s+'.v') for s in
        ['rf_process', 'rf_dqpsk_encoder', 'rf_dqpsk_decoder', 'rf_gardner_sync',
         'rf_gardner_ted', 'rf_gradner_nco', 'rf_gardner_interpolate_filter', 'rf_costas_top', 'rf_costas_flt', 'rf_rrc_filter']]
    suites = {
        'rrc': ('tb_rrc', [tests/'tb_rrc.sv', src/'rf_rrc_filter.v'], ['']),
        'costas': ('tb_costas', [tests/'tb_costas.sv', src/'rf_costas_top.v', src/'rf_costas_flt.v'], ['']),
        'differential': ('tb_differential_phase', [tests/'tb_differential_phase.sv', src/'rf_dqpsk_decoder.v'], ['']),
        'interpolate': ('tb_interpolate', [tests/'tb_interpolate.sv', src/'rf_gardner_interpolate_filter.v'], ['']),
        'credit': ('tb_credit', [tests/'tb_credit.sv', src/'eth_credit_status.v'], ['']),
        'tx': ('tb_tx_stream', rf, ['', 'stall']),
        'ddr': ('tb_ddr_queue', [tests/'tb_ddr_queue.sv', src/'eth2rf_ddr_queue.v'], ['', 'pressure']),
        'loopback': ('tb_rf_loopback', [tests/'tb_rf_loopback.sv', *rf], ['', 'phase1', 'phase2', 'phase3', 'continuous']),
        'system': ('tb_system_loopback', [tests/'tb_system_loopback.sv', tests/'tb_ddr_queue.sv', src/'eth2rf_ddr_queue.v', *rf], ['']),
        'ethernet': ('tb_ethernet_tx', [tests/'tb_ethernet_tx.sv', src/'eth_transceiver.v', src/'eth_crc.v'], ['']),
    }
    if args.work:
        root = Path(args.work).resolve()
        if root.exists() and any(root.iterdir()):
            raise RuntimeError('regression output directory must be empty')
        root.mkdir(parents=True, exist_ok=True)
    else:
        root = Path(tempfile.mkdtemp(prefix='gowinsdr-regression-'))
    print(f'Logs: {root}', flush=True)

    def run(command, cwd, logfile, expect_pass=False):
        result = subprocess.run(command, cwd=cwd, capture_output=True, text=True,
                                errors='replace', timeout=180)
        output = result.stdout + result.stderr
        (cwd/logfile).write_text(output, encoding='utf-8')
        if result.returncode or 'Fatal:' in output or 'FAIL' in output or (expect_pass and 'PASS ' not in output):
            print(output)
            raise SystemExit(f'Failed: {cwd/logfile}')
        for line in output.splitlines():
            if line.startswith('PASS '):
                print(line, flush=True)

    for name, (top, files, variants) in suites.items():
        if args.only and args.only != name:
            continue
        work = root/name
        work.mkdir()
        if name == 'rrc':
            coefficients = tests.parents[2]/'Matlab'/'filter_coef_plain.txt'
            (work/coefficients.name).write_bytes(coefficients.read_bytes())
        for file in files:
            # Vivado 2022 cannot parse the BOM in some checked-in Verilog.
            contents = file.read_text(encoding='utf-8-sig')
            if args.costas and file.name == 'rf_process.v':
                contents, count = re.subn(r"(\bCOSTAS_ENABLE\s*=\s*)1'b[01]",
                                          lambda m: m.group(1) + "1'b1", contents)
                if count != 1:
                    raise RuntimeError('expected one COSTAS_ENABLE parameter')
            if args.rrc and file.name == 'rf_process.v':
                contents, count = re.subn(r"(\bRRC_BYPASS_ENABLE\s*=\s*)1'b[01]",
                                          lambda m: m.group(1) + "1'b0", contents)
                if count != 1:
                    raise RuntimeError('expected one RRC_BYPASS_ENABLE parameter')
            (work/file.name).write_text(contents, encoding='utf-8')
        run([str(binpath/'xvlog.bat'), '--sv', *[f.name for f in files]], work, 'compile.log')
        run([str(binpath/'xelab.bat'), top, '-s', 'regression', '-timescale', '1ns/1ps'], work, 'elaborate.log')
        for variant in variants:
            command = [str(binpath/'xsim.bat'), 'regression', '-runall']
            if variant:
                command += ['-testplusarg', variant]
            run(command, work, f'run_{variant or "default"}.log', expect_pass=True)


if __name__ == '__main__':
    main()
