"""Build the real top in a temporary directory without modifying project impl.

Usage: python tests/check_implementation.py --gowin-shell <path-to-gw_sh.exe>
GAO is deliberately excluded. Read the resulting timing report before sign-off.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--gowin-shell', required=True)
    parser.add_argument('--costas', action='store_true', help='force Costas on in isolated top (also enabled by source default)')
    parser.add_argument('--rrc', action='store_true', help='force TX/RX RRC on in isolated top (also enabled by source default)')
    parser.add_argument('--work', help='empty output directory; defaults to a temporary directory')
    parser.add_argument('--tx-frame-level', type=int, choices=[0, 1],
                        help='isolated 1R1T TX_FRAME D0 level; D1 is its inverse')
    parser.add_argument('--tx-clock-taps', type=int, choices=range(256),
                        metavar='0..255', help='isolated RGMII forwarded-clock IODELAY override')
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[1]
    if args.work:
        work = Path(args.work).resolve()
        if work.exists() and any(work.iterdir()):
            raise RuntimeError('implementation output directory must be empty')
        work.mkdir(parents=True, exist_ok=True)
    else:
        work = Path(tempfile.mkdtemp(prefix='gowinsdr-implementation-'))
    top_text = (project/'src/top_sdr.v').read_text(encoding='utf-8-sig')
    def default_bit(name):
        match = re.search(r'\b' + name + r"\s*=\s*1'b([01])", top_text)
        if not match:
            raise RuntimeError('missing top-level parameter: ' + name)
        return int(match.group(1))
    manifest = {'costas': args.costas or bool(default_bit('COSTAS_ENABLE')),
                'rrc': args.rrc or not bool(default_bit('RRC_BYPASS_ENABLE')),
                'tx_frame_level': args.tx_frame_level,
                'tx_clock_taps': args.tx_clock_taps,
                'input_sources': {}, 'compiled_sources': {}}
    tcl = ['set_device -name GW5AT-60B GW5AT-LV60PG484AC1/I0',
           'set_option -top_module top', 'set_option -verilog_std sysv2017',
           'set_option -use_sspi_as_gpio 1']
    for entry in ET.parse(project/'GoWinSDRv2.gprj').findall('./FileList/File'):
        if entry.get('enable') == '1' and entry.get('type') in ('file.verilog', 'file.sdc', 'file.cst'):
            source = project/entry.get('path')
            manifest['input_sources'][str(source)] = hashlib.sha256(source.read_bytes()).hexdigest()
            if (args.costas or args.rrc) and source.name == 'top_sdr.v':
                contents = source.read_text(encoding='utf-8-sig')
                for enabled, name, value in [
                    (args.costas, 'COSTAS_ENABLE', 1),
                    (args.rrc, 'RRC_BYPASS_ENABLE', 0)
                ]:
                    if enabled:
                        contents, count = re.subn(
                            r'(\b' + name + r"\s*=\s*)1'b[01]",
                            lambda match: match.group(1) + "1'b" + str(value), contents)
                        if count != 1:
                            raise RuntimeError('expected one parameter: ' + name)
                source = work/'top_sdr.v'
                source.write_text(contents, encoding='utf-8')
            if args.tx_frame_level is not None and source.name == 'phy_ad9361_cmos_dev.v':
                contents = source.read_text(encoding='utf-8-sig')
                contents, count0 = re.subn(r'(\.D0\s*\()tx_frame(\s*\))',
                                          r"\g<1>1'b"+str(args.tx_frame_level)+r'\2', contents)
                contents, count1 = re.subn(r'(\.D1\s*\()~tx_frame(\s*\))',
                                          r"\g<1>1'b"+str(1-args.tx_frame_level)+r'\2', contents)
                if count0 != 1 or count1 != 1:
                    raise RuntimeError('expected exactly one TX_FRAME DDR primitive')
                source = work/'phy_ad9361_cmos_dev.v'
                source.write_text(contents, encoding='utf-8')
            if args.tx_clock_taps is not None and source.name == 'eth_transceiver.v':
                contents = source.read_text(encoding='utf-8-sig')
                contents, count = re.subn(r'RGMII_TX_CLOCK_DELAY_TAPS = \d+',
                                         'RGMII_TX_CLOCK_DELAY_TAPS = '+str(args.tx_clock_taps), contents)
                if count != 1:
                    raise RuntimeError('expected one RGMII clock delay parameter')
                source = work/'eth_transceiver.v'
                source.write_text(contents, encoding='utf-8')
            manifest['compiled_sources'][str(source)] = hashlib.sha256(source.read_bytes()).hexdigest()
            tcl.append('add_file {' + source.as_posix() + '}')
    tcl += ['run syn', 'run pnr', 'exit']
    script = work/'check.tcl'
    script.write_text('\n'.join(tcl)+'\n', encoding='utf-8')
    (work/'build_manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(f'Build directory: {work}', flush=True)
    result = subprocess.run([args.gowin_shell, str(script)], cwd=work,
                            capture_output=True, text=True, errors='replace', timeout=600)
    output = result.stdout + result.stderr
    (work/'build.log').write_text(output, encoding='utf-8')
    print(output[-4000:])
    if result.returncode or 'ERROR ' in output or 'Bitstream generation completed' not in output:
        raise SystemExit('Build did not complete; see build.log')
    print(f'Timing report (must be reviewed): {work / "impl/pnr/project.tr.html"}')


if __name__ == '__main__':
    main()
