"""Static checks for the packaged files; does not run EDA or inference."""
from pathlib import Path
import csv
import re

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / "software/reference"
EXPECTED = {
    "feature_extractor_0_weight.txt": 150, "feature_extractor_0_bias.txt": 6,
    "feature_extractor_3_weight.txt": 2400, "feature_extractor_3_bias.txt": 16,
    "classifier_0_weight.txt": 48000, "classifier_0_bias.txt": 120,
    "classifier_2_weight.txt": 10080, "classifier_2_bias.txt": 84,
    "classifier_4_weight.txt": 840, "classifier_4_bias.txt": 10,
}
def ints(p):
    data = [int(v) for v in p.read_text().split()]
    assert all(-32768 <= v <= 32767 for v in data), p
    return data
for folder, n in [("10_images",10), ("100_images_earlier",100),
                  ("updated_LeNet5_100_Regression",100)]:
    d = REF / folder
    for name, count in EXPECTED.items():
        assert len(ints(d / "weights" / name)) == count, (folder, name)
    images = sorted((d / "test_inputs").glob("image_*.txt"))
    assert len(images) == n, folder
    for p in images:
        assert len(ints(p)) == 1024, p
    if n == 100:
        gold = [p for p in (d / "golden_outputs").iterdir() if p.is_dir()]
        assert len(gold) == 100, folder
        assert all(len(list(p.glob("*.txt"))) == 12 for p in gold), folder
        rows = list(csv.DictReader((d / "100_image_summary.csv").open()))
        assert len(rows) == 100, folder
        print(f"{folder}: {n} images, {sum(r['correct'].lower() == 'true' for r in rows)}/100 in supplied software CSV")
    else:
        assert len(list((d / "golden_outputs").glob("*.txt"))) == 13
        print(f"{folder}: {n} images, 13 image-0 golden tensors")
    print("  weight dimensions and pixel counts OK")
for name, count, width in [("weight_rom.mem",15422,16),("bias_rom.mem",60,16),("test_images.mem",10240,4)]:
    p = ROOT / "rtl/04_shared_array/mem" / name
    words = p.read_text().split()
    assert len(words) == count and all(re.fullmatch(r"[0-9a-fA-F]{"+str(width)+r"}", w) for w in words), p
    print(f"{name}: {count} words, {width*4}-bit")
print("Static package checks passed. No RTL simulations were run.")
