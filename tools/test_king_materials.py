"""Offline checks for both texture tiers and periodic feather placement."""
import unittest

import numpy as np
from PIL import Image

import king_materials as tiles


class KingTextures(unittest.TestCase):
    def test_feathers_wrap_with_the_same_seed(self):
        # Include negative rows and the next row visible between tips.
        cells = np.arange(8 * 12 * 4).reshape(8, 12, 4) / 384
        v, u = np.mgrid[-1:9:0.125, -1:13:0.125]
        for row in (np.floor(v - .08), np.floor(v - .08) + 1):
            expected = tiles.feather_cell(u, v, row, cells)
            for dx, dy in ((12, 0), (0, 8), (-12, -8)):
                actual = tiles.feather_cell(u + dx, v + dy, row + dy, cells)
                for a, b in zip(expected, actual):
                    np.testing.assert_allclose(a, b, atol=1e-6)

    def test_surface_maps(self):
        for size, folder in ((2048, tiles.out), (1024, tiles.out / "maps_1024")):
            for family in ("pelt", "plume", "scale"):
                for role in ("tone", "rough", "normal"):
                    path = folder / f"{family}_{role}.png"
                    with self.subTest(path=path), Image.open(path) as image:
                        self.assertEqual(image.size, (size, size))
                        self.assertEqual(image.mode, "RGB" if role == "normal" else "L")
                        if role == "normal":
                            normal = np.asarray(image, dtype=np.float32) / 127.5 - 1
                            self.assertGreater(normal[..., 2].min(), 0)
                            length = np.linalg.norm(normal, axis=-1)
                            self.assertLess(np.abs(length - 1).max(), .007)
                        else:
                            # Coarse locks and vanes must survive mip filtering.
                            mip = image.resize((128, 128), Image.Resampling.BOX)
                            self.assertGreater(np.asarray(mip).std(), 2)


if __name__ == "__main__":
    unittest.main()
