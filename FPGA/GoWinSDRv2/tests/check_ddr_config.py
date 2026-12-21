"""Board geometry guard for Tang Mega 60K's x16, 4-Gbit DDR3.

Gowin IPC v3 stores menu indices: COL_ADDR=0 means 10 columns;
ROW_ADDR=3 means 15 rows. Confirmed using the official report_property API.
This check does not replace physical DDR memory testing.
"""
import configparser
from pathlib import Path
import re


def main():
    src = Path(__file__).resolve().parents[1]/'src'
    ipc = configparser.ConfigParser()
    ipc.read(src/'ddr3_memory_interface_200/ddr3_memory_interface_200/ddr3_memory_interface_200.ipc')
    expected = {'COL_ADDR': '0', 'ROW_ADDR': '3', 'DQ_WIDTH': '1',
                'DRAM_WIDTH': '1', 'CLK_RATIO': '1:4', 'MEMORY_CLK': '200'}
    for key, value in expected.items():
        actual = ipc['Config'][key]
        if actual != value:
            raise SystemExit(f'DDR geometry mismatch: {key}={actual}, expected {value}')
    top = (src/'top_sdr.v').read_text(encoding='utf-8-sig')
    queue = (src/'eth2rf_ddr_queue.v').read_text(encoding='utf-8-sig')
    cst = (src/'sdr_base.cst').read_text(encoding='utf-8-sig')
    for name, text in [('top', top), ('queue', queue)]:
        if not re.search(r'\[\s*14\s*:\s*0\s*\]\s+ddr_addr\b', text):
            raise SystemExit(f'{name}: DDR A14 is missing')
    if '.O_ddr_addr(ddr_addr)' not in queue or 'ddr_addr_unused' in queue:
        raise SystemExit('DDR address MSB is discarded')
    if not re.search(r'IO_LOC\s+"ddr_addr\[14\]"\s+D1\s*;', cst):
        raise SystemExit('DDR A14 pin constraint is missing')
    print('PASS DDR configuration: 15 row bits, 10 column bits, x16, 200 MHz/4, A14 connected')


if __name__ == '__main__':
    main()
