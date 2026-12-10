"""Packs path_tracker.pt into one small file the website can read.

python export_path_tracker.py path/to/path_tracker.pt
"""
import sys
from pathlib import Path

import numpy as np
import torch

ORDER = ["gru.weight_ih_l0", "gru.weight_hh_l0", "gru.bias_ih_l0", "gru.bias_hh_l0",
         "gru.weight_ih_l1", "gru.weight_hh_l1", "gru.bias_ih_l1", "gru.bias_hh_l1",
         "head.0.weight", "head.0.bias", "head.2.weight", "head.2.bias"]
weights = torch.load(sys.argv[1], map_location="cpu", weights_only=True)
out = Path(__file__).resolve().parent.parent / "web" / "public" / "path_tracker.bin"
np.concatenate([weights[k].numpy().astype("<f4").ravel() for k in ORDER]).tofile(out)
print(out, out.stat().st_size, "bytes")
