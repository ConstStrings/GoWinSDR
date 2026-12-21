"""Actual RTL TX -> fractional resampling + complex AWGN -> actual RTL RX.

SNR means complex sample power / complex noise power, NOT Eb/N0.
--rrc enables actual TX pulse shaping and RX matching; --costas enables carrier recovery.
Reports conditional payload BER AND delivery coverage; missing frames are
never counted as zero-error payload. Behavioral vendor-IP caveats still apply.
"""
import argparse
import hashlib
import json
import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--vivado-bin', required=True)
    ap.add_argument('--work', type=Path)
    ap.add_argument('--frames', type=int, default=8)
    ap.add_argument('--bytes', type=int, default=512)
    ap.add_argument('--seed', type=int, default=20261004)
    ap.add_argument('--rx-gain', type=float, default=0.5)
    ap.add_argument('--only', help='comma separated case names')
    ap.add_argument('--embedded-sync', action='store_true', help='include legal sync-word bytes inside payload')
    ap.add_argument('--bad-length', action='store_true', help='corrupt first on-air length to 65535; following frames must recover')
    ap.add_argument('--legacy-slicer', action='store_true', help='A/B test sign-first decisions; framing fixes remain enabled')
    ap.add_argument('--costas', action='store_true', help='enable actual RTL carrier recovery')
    ap.add_argument('--rrc', action='store_true', help='enable actual 4-sps TX/RX RRC RTL')
    ap.add_argument('--burst', action='store_true', help='disable idle carrier/training symbols between bursts')
    ap.add_argument('--strict', action='store_true', help='fail if any selected case does not recover all legal frames exactly')
    args = ap.parse_args()
    if args.frames < 2 or not 69 <= args.bytes <= 1472 or not 0 < args.rx_gain <= 1:
        ap.error('use at least 2 frames and 69..1472 payload bytes')
    work = args.work or Path(tempfile.mkdtemp(prefix='gowinsdr-channel-'))
    work.mkdir(parents=True, exist_ok=True)
    print(f'Logs: {work}', flush=True)
    tests = Path(__file__).resolve().parent
    src = tests.parent / 'src'
    binpath = Path(args.vivado_bin)
    files = [tests/'tb_rf_channel.sv',tests/'tb_tx_stream.sv',tests/'tb_interpolate.sv'] + [src/(s+'.v') for s in
        ['rf_process','rf_dqpsk_encoder','rf_dqpsk_decoder','rf_gardner_sync',
         'rf_gardner_ted','rf_gradner_nco','rf_gardner_interpolate_filter','rf_costas_top','rf_costas_flt','rf_rrc_filter']]
    def run(cmd, log):
        p = subprocess.run(cmd,cwd=work,capture_output=True,text=True,errors='replace',timeout=240)
        output = p.stdout+p.stderr
        (work/log).write_text(output,encoding='utf-8')
        if p.returncode or 'Fatal:' in output:
            raise RuntimeError(f'{work/log}\n{output[-2500:]}')
    for file in files:
        (work/file.name).write_text(file.read_text(encoding='utf-8-sig'),encoding='utf-8')
    (work/'manifest.json').write_text(json.dumps(dict(seed=args.seed,frames=args.frames,
        bytes=args.bytes,embedded_sync=args.embedded_sync,bad_length=args.bad_length,legacy_slicer=args.legacy_slicer,
        sample_rate=30720000,symbol_rate=7680000,rx_gain=args.rx_gain,costas=args.costas,rrc=args.rrc,burst=args.burst,
        sources={str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in files}),indent=2))
    defines = (['-d','LEGACY_SIGN'] if args.legacy_slicer else []) + (['-d','ENABLE_COSTAS'] if args.costas else [])
    if args.rrc: defines += ['-d','ENABLE_RRC']
    if args.burst: defines += ['-d','BURST_ONLY']
    run([str(binpath/'xvlog.bat'),'--sv',*defines,*[f.name for f in files]],'compile.log')
    run([str(binpath/'xelab.bat'),'tb_rf_channel','-s','channel','-timescale','1ns/1ps'],'elaborate.log')
    rng = np.random.default_rng(args.seed)
    expected = rng.integers(0,256,(args.frames,args.bytes),dtype=np.uint8)
    if args.embedded_sync:
        expected[:,65:69]=np.array([0xeb,0x90,0xca,0xd3],dtype=np.uint8)
    (work/'payload.txt').write_text(f'{args.frames} {args.bytes} {65535 if args.bad_length else args.bytes}\n'+'\n'.join(map(str,expected.flat))+'\n')
    run([str(binpath/'xsim.bat'),'channel','-runall','-testplusarg','capture'],'capture.log')
    tx = np.loadtxt(work/'tx_samples.txt')
    tx_rrc_clips=int((work/'tx_metrics.txt').read_text())
    # Continuous-time proxy: first-order interpolation of the DAC sample
    # stream, not a model of the AD936x reconstruction/receive filters.
    cases = [
        ('clean',100,0.0,0),('frac025',100,0.25,0),('frac050',100,0.5,0),('frac075',100,0.75,0),
        ('snr30',30,0.37,0),('snr20',20,0.37,0),('snr15',15,0.37,0),('snr10',10,0.37,0),
        ('ppm100',30,0.37,100),('ppm_m100',30,0.37,-100),
        ('ppm500',30,0.37,500),('ppm_m500',30,0.37,-500),
        ('phase45',30,0.37,0),('phase75',30,0.37,0),('cfo1000',30,0.37,0),
        ('phase45_snr20',20,0.37,0),('phase45_snr15',15,0.37,0),
        ('snr20_ppm500',20,0.37,500),('snr20_ppm_m500',20,0.37,-500),
        ('frac137',30,1.37,0),('frac237',30,2.37,0),('frac337',30,3.37,0),
        ('cfo_m1000',30,0.37,0),('cfo10000',30,0.37,0),('cfo_m10000',30,0.37,0),
        ('cfo30000',30,0.37,0),('cfo_m30000',30,0.37,0),
        ('cfo10000_snr20',20,0.37,0),('cfo_m10000_snr20',20,0.37,0),
        ('cfo50000',30,0.37,0),('cfo_m50000',30,0.37,0),
        ('cfo100000',30,0.37,0),('cfo_m100000',30,0.37,0),
    ]
    results=[]
    known_names={case[0] for case in cases}
    if args.only and not set(args.only.split(',')) <= known_names:
        ap.error('unknown case name in --only')
    popcount=np.array([i.bit_count() for i in range(256)])
    for name,snr,delay,ppm in cases:
        if args.only and name not in args.only.split(','): continue
        # Positive ppm means advancing farther through TX per RX sample.
        t=np.arange(math.ceil((len(tx)+64)/(1+ppm*1e-6)))*(1+ppm*1e-6)-32-delay
        clean=np.column_stack([np.interp(t,np.arange(len(tx)),tx[:,i],left=0,right=0) for i in range(2)])*args.rx_gain
        phase_deg=45 if name.startswith('phase45') else (75 if name=='phase75' else 0)
        cfo_text=name[3:].split('_')
        cfo_hz=int(cfo_text[0]) if name.startswith('cfo') and cfo_text[0] else (-int(cfo_text[1][1:]) if name.startswith('cfo_m') else 0)
        angle=phase_deg*np.pi/180+2*np.pi*cfo_hz*np.arange(len(clean))/30720000
        rotated=(clean[:,0]+1j*clean[:,1])*np.exp(1j*angle)
        clean=np.column_stack([rotated.real,rotated.imag])
        power=float(np.mean(np.sum(clean[2000:-2000]**2,axis=1)))
        sigma=math.sqrt(power/(2*10**(snr/10))) if snr<100 else 0
        noise=np.random.default_rng(args.seed+sum(map(ord,name))).normal(0,sigma,clean.shape)
        analog=clean+noise
        clipped=int(np.count_nonzero((analog < -2048)|(analog > 2047)))
        samples=np.clip(np.rint(analog),-2048,2047).astype(int)
        np.savetxt(work/'channel_samples.txt',samples,fmt='%d')
        run([str(binpath/'xsim.bat'),'channel','-runall'],f'{name}.log')
        rx_rrc_clips=int((work/'rx_metrics.txt').read_text())
        events=(work/'rx_events.txt').read_text()
        (work/f'{name}_events.txt').write_text(events)
        (work/f'{name}_trace.txt').write_text((work/'timing_trace.txt').read_text())
        frames=[]; current=None
        for line in events.splitlines():
            fields=line.split()
            if fields[0]=='H':
                if current is not None: frames.append(current)
                current={'cycle':int(fields[1]),'payload':[],'complete':False}
            elif fields[0]=='P' and current is not None: current['payload'].append(int(fields[2]))
            elif fields[0]=='E' and current is not None:
                current['complete']=True;frames.append(current);current=None
        if current is not None: frames.append(current)
        seen=set();good=0;bit_errors=0;compared_bits=0;ambiguous=0;first_good=None;illegal_delivered=0
        for frame in frames:
            data=np.asarray(frame['payload'],dtype=np.uint8)
            if len(data)!=args.bytes or not frame['complete']: ambiguous+=1;continue
            distances=popcount[np.bitwise_xor(expected,data)].sum(axis=1)
            index=int(np.argmin(distances));errors=int(distances[index])
            # Independent random payloads have distance ~50%; no forced
            # alignment of garbage or a second copy of an already seen frame.
            if errors>args.bytes*8*0.2 or index in seen: ambiguous+=1;continue
            if args.bad_length and index==0: illegal_delivered+=1;continue
            seen.add(index);bit_errors+=errors;compared_bits+=args.bytes*8
            if errors==0:
                good+=1
                if first_good is None:first_good=frame['cycle']
        trace=np.loadtxt(work/'timing_trace.txt',ndmin=2)
        tail=trace[len(trace)//2:,1]
        result=dict(case=name,snr_db=snr,fractional_delay=delay,ppm=ppm,seed=args.seed,phase_deg=phase_deg,cfo_hz=cfo_hz,burst=args.burst,
            channel_signal_power=power,noise_sigma_per_component=sigma,
            sent=args.frames,valid_sent=args.frames-int(args.bad_length),headers=len(frames),matched=len(seen),good=good,
            frame_error_rate=1-good/(args.frames-int(args.bad_length)),ambiguous_or_incomplete=ambiguous,
            illegal_delivered=illegal_delivered,embedded_sync=args.embedded_sync,bad_length=args.bad_length,legacy_slicer=args.legacy_slicer,
            compared_bits=compared_bits,bit_errors=bit_errors,
            conditional_ber=bit_errors/compared_bits if compared_bits else None,
            clipped_components=clipped,first_good_sample=first_good,
            tx_rrc_clipped_components=tx_rrc_clips,rx_rrc_clipped_components=rx_rrc_clips,
            wn_mean=float(tail.mean()),wn_std=float(tail.std()),costas=args.costas,rrc=args.rrc,rx_gain=args.rx_gain,
            carrier_estimate_hz=float(trace[len(trace)//2:,3].mean()*30720000/2**32),
            carrier_estimate_std_hz=float(trace[len(trace)//2:,3].std()*30720000/2**32))
        results.append(result)
        print(json.dumps(result),flush=True)
        (work/'results.json').write_text(json.dumps(results,indent=2))
    if args.strict and any(
        r['good']!=r['valid_sent'] or r['illegal_delivered'] or
        (args.rrc and (r['tx_rrc_clipped_components'] or r['rx_rrc_clipped_components'])) or
        (args.costas and abs(r['carrier_estimate_hz']-r['cfo_hz'])>250)
        for r in results
    ):
        raise SystemExit('Strict channel regression failed; inspect frame coverage and carrier estimate (250 Hz tolerance).')
    print('Completed; low-SNR failures are measurements, not automatically RTL defects.',flush=True)


if __name__=='__main__': main()
