# Fails when HANDOVER.md accumulates. The fix is ALWAYS to move content to its real home
# (README / PRODUCT / docs/OPERATIONS / the vault), never to raise MAX.
import re
import unittest
from pathlib import Path

MAX = 200
HANDOVER = Path(__file__).resolve().parent.parent / "HANDOVER.md"


class HandoverBudget(unittest.TestCase):
    def test_handover_stays_a_current_state_note(self):
        if not HANDOVER.exists():
            return
        lines = HANDOVER.read_text(encoding="utf-8").splitlines()
        self.assertLessEqual(len(lines), MAX, "HANDOVER.md is too long; move content, do not raise MAX")
        dated = [l for l in lines if re.match(r"^#{1,4} .*\d{4}-\d{2}-\d{2}", l)]
        self.assertEqual(dated, [], "dated headings belong in git log, not the handover")


if __name__ == "__main__":
    unittest.main()
