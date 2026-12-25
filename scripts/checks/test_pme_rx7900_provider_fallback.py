import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "shared/cpp/plezy_motion_engine/pme_runtime.cpp"


class Rx7900ProviderFallbackTests(unittest.TestCase):
    def test_required_target_skips_other_gpu_candidates_before_open(self):
        source = RUNTIME.read_text(encoding="utf-8")
        loop_start = source.index("for (size_t order_index = 0; order_index < provider_order.size()")
        loop_end = source.index("const bool cancelled = config->is_cancelled", loop_start)
        loop = source[loop_start:loop_end]

        guard = (
            "session->rx_7900_xt_target_required && candidate.device_kind == PME_DEVICE_GPU && !builtin_dml"
        )
        self.assertIn(guard, loop)
        self.assertIn("skipping a generic GPU provider that could select another adapter", loop)
        self.assertLess(loop.index(guard), loop.index("const bool opened_candidate"))

    def test_target_guard_preserves_npu_and_cpu_fallback_paths(self):
        source = RUNTIME.read_text(encoding="utf-8")
        loop_start = source.index("for (size_t order_index = 0; order_index < provider_order.size()")
        loop_end = source.index("const bool cancelled = config->is_cancelled", loop_start)
        loop = source[loop_start:loop_end]

        self.assertIn("candidate.device_kind == PME_DEVICE_GPU && !builtin_dml", loop)
        self.assertIn("std::stable_partition(provider_order.begin(), provider_order.end()", source)
        self.assertIn("candidate.device_kind == PME_DEVICE_NPU", source)
        self.assertIn("if (!opened && config->allow_cpu_provider && !cancelled)", source)


if __name__ == "__main__":
    unittest.main()
