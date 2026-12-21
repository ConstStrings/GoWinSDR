"""Check physical TX byte order/FCS with Gowin's actual IDDR/ODDR/IODELAY models.

The PLL alone is replaced by a clock stub. This is a functional simulation,
not a board timing sign-off. Pass --gowin-ide and --vivado-bin installation paths.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--gowin-ide', required=True)
    p.add_argument('--vivado-bin', required=True)
    p.add_argument('--work')
    a = p.parse_args()
    tests = Path(__file__).resolve().parent
    src = tests.parent/'src'
    work = Path(a.work).resolve() if a.work else Path(tempfile.mkdtemp(prefix='gowinsdr-pins-'))
    if a.work and work.exists() and any(work.iterdir()):
        p.error('--work must be empty')
    work.mkdir(parents=True, exist_ok=True)
    files = [Path(a.gowin_ide)/'simlib/gw5a/prim_sim.v',
             src/'gowin_ddr/eth_ddr.v', src/'gowin_ddr/eth_GMII2RGMII.v',
             src/'eth_rxdv_ddr/eth_rxdv_ddr.v', src/'eth_crc.v',
             src/'eth_transceiver.v', tests/'tb_rgmii_pins.sv']
    manifest = {}
    for f in files:
        manifest[str(f)] = hashlib.sha256(f.read_bytes()).hexdigest()
        # Vivado 2022's Verilog parser does not accept UTF-8 BOMs.
        (work/f.name).write_text(f.read_text(encoding='utf-8-sig'), encoding='utf-8')
    (work/'sources.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    commands = [('xvlog.bat', '-sv', *[f.name for f in files]),
                ('xelab.bat', 'tb_rgmii_pins', '-s', 'pins'),
                ('xsim.bat', 'pins', '-runall')]
    print(f'Logs: {work}', flush=True)
    for i, cmd in enumerate(commands):
        r = subprocess.run([str(Path(a.vivado_bin)/cmd[0]), *cmd[1:]], cwd=work,
                           capture_output=True, text=True, errors='replace', timeout=180)
        output = r.stdout+r.stderr
        (work/f'{i}.log').write_text(output, encoding='utf-8')
        if r.returncode or 'ERROR:' in output or 'Fatal:' in output:
            raise SystemExit(output[-3000:])
    if 'PASS all physical RGMII frames' not in output:
        raise SystemExit('Missing physical pin test completion')
    print('\n'.join(s for s in output.splitlines() if s.startswith('PASS ')))


if __name__ == '__main__':
    main()
