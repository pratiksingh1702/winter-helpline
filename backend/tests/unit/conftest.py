import sys
from pathlib import Path

LAYER_PATH = Path(__file__).resolve().parents[2] / "layers" / "common" / "python"
if str(LAYER_PATH) not in sys.path:
    sys.path.insert(0, str(LAYER_PATH))
