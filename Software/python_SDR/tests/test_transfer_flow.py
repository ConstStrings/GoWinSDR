"""Host flow-control regression tests; run with python -m unittest discover -s tests -v."""
import importlib.util
import os
from pathlib import Path
import socket
import struct
import threading
import time
import unittest
from unittest.mock import patch
from PyQt6.QtCore import Qt

source = Path(os.environ.get('SDR_WORKER', Path(__file__).resolve().parents[1] / 'ethernet_worker.py'))
spec = importlib.util.spec_from_file_location('worker_under_test', source)
worker_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(worker_module)


def credit(slots, sequence):
    return b'CRED\x01' + struct.pack('!HH', slots, sequence)


class TransferFlowTests(unittest.TestCase):
    def test_credit_display_is_bounded_without_delaying_admission_state(self):
        w = worker_module.EthernetWorker()
        displayed = []
        w.ddr_credit_updated.connect(lambda *args: displayed.append(args),
                                    Qt.ConnectionType.DirectConnection)
        tick = [10.0]
        with patch.object(worker_module.time, 'monotonic', side_effect=lambda: tick[0]):
            for sequence in range(500):
                tick[0] = 10.0 + sequence / 1000
                self.assertTrue(w._handle_credit_packet(credit(sequence % 2, sequence)))
                self.assertEqual(w.credit_sequence, sequence)
                self.assertEqual(w.credit_packets, sequence % 2)
            self.assertLessEqual(len(displayed), 6)
            # Connection/fallback transitions must remain immediately visible.
            w.credit_timeout_fallback = True
            w._emit_credit_status()
            self.assertEqual(displayed[-1], (1, True, True))
            w._reset_credit_state()
            self.assertEqual(displayed[-1], (0, False, False))

    def test_progress_coalescing_always_delivers_start_and_completion(self):
        w = worker_module.EthernetWorker()
        for direction, signal in [('send', w.file_send_progress),
                                  ('receive', w.file_receive_progress)]:
            displayed = []
            signal.connect(lambda *args, target=displayed: target.append(args),
                           Qt.ConnectionType.DirectConnection)
            with patch.object(worker_module.time, 'monotonic', return_value=20.0):
                w._emit_file_progress(direction, 0, 1024, 0.0)
                for completed in range(1, 1024):
                    w._emit_file_progress(direction, completed, 1024, 10.0)
                w._emit_file_progress(direction, 1024, 1024, 10.0)
            self.assertEqual(displayed, [(0, 1024, 0.0), (1024, 1024, 10.0)])

    def test_file_duplicate_header_and_completion_retransmissions(self):
        w = worker_module.EthernetWorker()
        w.is_lan_mode = True
        w.enable_file_reception = True
        received = []
        w.file_received.connect(lambda name, data: received.append((name, data)),
                                Qt.ConnectionType.DirectConnection)
        peer = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        peer.bind(('127.0.0.1', 0))
        peer.settimeout(1)
        w.start_listening('127.0.0.1', 0, *peer.getsockname())
        deadline = time.monotonic() + 2
        while (not w.sock or not w.sock.getsockname()[1]) and time.monotonic() < deadline:
            time.sleep(0.001)
        target = w.sock.getsockname()

        def send_and_check_ack(prefix, seq, data):
            peer.sendto(w._pack_data(prefix, seq, data), target)
            packet, _ = peer.recvfrom(2048)
            self.assertEqual(packet, w._pack_data(worker_module.PREFIX_ACK, seq, b''))
            time.sleep(0.01)  # ACK is emitted before application delivery.

        try:
            send_and_check_ack(worker_module.PREFIX_FILE_INFO, 1000, b'test.bin:6')
            send_and_check_ack(worker_module.PREFIX_FILE_DATA, 1001, b'abc')
            send_and_check_ack(worker_module.PREFIX_FILE_INFO, 1000, b'test.bin:6')
            self.assertEqual(w.recv_base, 1002, 'duplicate metadata restarted the active file')
            self.assertEqual(bytes(w.file_buffer), b'abc')
            send_and_check_ack(worker_module.PREFIX_FILE_DATA, 1002, b'def')
            self.assertEqual(received, [('test.bin', b'abcdef')])
            # Discard the original ACKs, then resend both an earlier chunk
            # and the final chunk after receive completion.
            send_and_check_ack(worker_module.PREFIX_FILE_DATA, 1001, b'abc')
            send_and_check_ack(worker_module.PREFIX_FILE_DATA, 1002, b'def')
            self.assertEqual(w.recv_base, 1003)
            self.assertEqual(len(received), 1)
            send_and_check_ack(worker_module.PREFIX_FILE_INFO, 2000, b'next.bin:3')
            send_and_check_ack(worker_module.PREFIX_FILE_DATA, 2001, b'xyz')
            self.assertEqual(received[-1], ('next.bin', b'xyz'))
        finally:
            w._running = False
            if w._recv_thread:
                w._recv_thread.join(1)
            peer.close()

    def test_ack_before_credit_does_not_block_receiver(self):
        w = worker_module.EthernetWorker()
        peer = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        peer.bind(('127.0.0.1', 0))
        peer.settimeout(0.1)
        stop = threading.Event()
        w.start_listening('127.0.0.1', 0, *peer.getsockname())
        deadline = time.monotonic() + 2
        while (not w.sock or not w.sock.getsockname()[1]) and time.monotonic() < deadline:
            time.sleep(0.001)
        w._handle_credit_packet(credit(1, 0))

        def receiver():
            sequence = 0
            while not stop.is_set():
                try:
                    packet, addr = peer.recvfrom(2048)
                except socket.timeout:
                    continue
                sequence += 1
                seq = struct.unpack('!BI', packet[:5])[1]
                # ACK deliberately precedes CRED: the receive loop must be
                # able to process both while the sender waits for a slot.
                peer.sendto(w._pack_data(worker_module.PREFIX_ACK, seq, b''), addr)
                peer.sendto(credit(1, sequence), addr)

        thread = threading.Thread(target=receiver, daemon=True)
        thread.start()
        try:
            start = time.monotonic()
            ok = w._send_sr_stream(worker_module.PREFIX_FILE_DATA, 100, [b'x' * 1024] * 8)
            elapsed = time.monotonic() - start
            print(f'\nACK-before-CRED: {elapsed:.3f}s, credit timeouts={w.credit_timeouts}')
            self.assertTrue(ok)
            self.assertEqual(w.credit_timeouts, 0)
            self.assertLess(elapsed, 0.5)
        finally:
            w._running = False
            stop.set()
            thread.join(1)
            if w._recv_thread:
                w._recv_thread.join(1)
            peer.close()

    def test_lan_mode_never_waits_for_fpga_credit(self):
        w = worker_module.EthernetWorker()
        w._running = True
        w.is_lan_mode = True
        w.credit_bootstrap_sent = True
        start = time.monotonic()
        self.assertTrue(w._reserve_credit_slot(timeout=0.02))
        self.assertLess(time.monotonic() - start, 0.015)
        self.assertEqual(w.credit_timeouts, 0)

    def test_stop_cancels_credit_wait(self):
        w = worker_module.EthernetWorker()
        w._running = False
        w.credit_bootstrap_sent = True
        self.assertFalse(w._reserve_credit_slot(timeout=0.01))

    def test_credit_wrap_and_old_report(self):
        w = worker_module.EthernetWorker()
        w._handle_credit_packet(credit(1, 65535))
        w.credit_sent_count = 1
        w._handle_credit_packet(credit(1, 0))
        self.assertEqual(w.credit_acknowledged_sends, 1)
        w._handle_credit_packet(credit(0, 65535))
        self.assertEqual(w.credit_sequence, 0)
        self.assertEqual(w.credit_packets, 1)

    def test_lost_ingress_packet_does_not_poison_all_future_credit(self):
        w = worker_module.EthernetWorker()
        w._running = True
        w._handle_credit_packet(credit(1, 100))
        self.assertTrue(w._reserve_credit_slot())  # lost before reaching FPGA
        self.assertTrue(w._reserve_credit_slot(timeout=0.001))  # recovery probe
        w._handle_credit_packet(credit(1, 101))  # FPGA saw only the probe
        with w.credit_cv:
            self.assertEqual(w._credit_slots_available_locked(), 1)
        self.assertEqual(w.credit_timeouts, 1)

    def test_timeout_fallback_is_bounded(self):
        w = worker_module.EthernetWorker()
        w._running = True
        w._handle_credit_packet(credit(0, 20))
        self.assertTrue(w._reserve_credit_slot(timeout=0.001))
        with w.credit_cv:
            self.assertEqual(w._credit_slots_available_locked(), 0)
        self.assertTrue(w._reserve_credit_slot(timeout=0.001))
        self.assertEqual(w.credit_timeouts, 2)

    def test_retry_wait_does_not_hold_ack_lock(self):
        w = worker_module.EthernetWorker()
        w.sr_transfer_active = True
        w.send_buffer[7] = b'packet'
        entered = threading.Event()
        release = threading.Event()
        def blocked_send(packet):
            entered.set()
            return release.wait(1)
        w._send_udp_payload = blocked_send
        t = threading.Thread(target=w._sr_handle_timeout, args=(7,))
        t.start()
        try:
            self.assertTrue(entered.wait(1))
            acquired = w.sr_lock.acquire(timeout=0.05)
            self.assertTrue(acquired, 'retransmit blocked ACK processing')
            if acquired:
                w.send_buffer.pop(7)
                w.sr_lock.release()
        finally:
            release.set()
            t.join(1)
            for timer in w.send_timers.values():
                timer.cancel()
        self.assertFalse(w.send_timers)

    def test_fpga_reset_can_establish_new_credit_epoch(self):
        w = worker_module.EthernetWorker()
        w._running = True
        w._handle_credit_packet(credit(0, 1000))
        w._handle_credit_packet(credit(1, 0))  # initially looks like old UDP
        self.assertEqual(w.credit_sequence, 1000)
        self.assertTrue(w._reserve_credit_slot(timeout=0.001))
        w._handle_credit_packet(credit(1, 1))
        self.assertTrue(w.credit_known)
        self.assertEqual(w.credit_sequence, 1)


if __name__ == '__main__':
    unittest.main()
