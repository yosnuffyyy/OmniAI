import unittest
from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from guest import seal, restore, Console, SIZE, LIMIT


class GuestTests(unittest.TestCase):
    def test_checkpoint(self):
        base = bytes(SIZE)
        disk = b'x' + base[1:-1] + b'y'
        key = AESGCM(AESGCM.generate_key(bit_length=256))
        blob = seal(key, base, disk)
        self.assertLess(len(blob), 10000)
        self.assertEqual(restore(key, base, blob), disk)
        with self.assertRaises(InvalidTag):
            restore(key, disk, blob)
        with self.assertRaises(InvalidTag):
            restore(key, base, blob[:-1] + bytes([blob[-1] ^ 1]))
        with self.assertRaises(ValueError):
            seal(key, base, b'z' * SIZE)
        with self.assertRaises(ValueError):
            restore(key, base, blob[:8])

    def test_console(self):
        stream = Console()
        stream.feed(b'x' * LIMIT)
        with self.assertRaises(BufferError):
            stream.feed(b'y')
        self.assertEqual(len(stream.data), LIMIT)
