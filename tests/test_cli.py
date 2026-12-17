import json
import os
import platform
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
# The upstream baidu/Unlimited-SVG inference scripts extract the SVG with this
# same rule; the 4D component must behave identically.
SVG_PATTERN = re.compile(r"<svg\b.*</svg>", re.DOTALL)


def native_target():
    if os.name == "nt":
        machine = platform.machine().lower()
        if machine in ("arm64", "aarch64"):
            return "windows-arm64"
        return "windows-x64"
    machine = platform.machine().lower()
    if machine in ("arm64", "aarch64"):
        return "macos-arm64"
    return "macos-x64"


def executable_path(target):
    name = "llama-mtmd-cli" + (".exe" if target.startswith("windows") else "")
    return ROOT / "build" / target / name


class CliContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        selected = os.environ.get("TEST_CLI_LANGUAGE")
        if selected == "none":
            raise unittest.SkipTest("CLI toolchains disabled by TEST_CLI_LANGUAGE=none")
        config = json.loads((ROOT / "template.json").read_text(encoding="utf-8"))
        if config.get("language") != "cpp":
            raise RuntimeError("template.json must configure the cpp language")
        target = native_target()
        cls.target = target
        cls.executable = executable_path(target)
        if not cls.executable.is_file():
            result = subprocess.run(
                [sys.executable, str(ROOT / "scripts" / "build_cli.py"),
                 "--root", str(ROOT), "--target", target],
                capture_output=True, text=True, timeout=3600,
            )
            if result.returncode:
                raise RuntimeError(
                    "CLI build failed:\n" + result.stdout + result.stderr
                )
        if not cls.executable.is_file():
            raise RuntimeError("built CLI executable is missing: " + str(cls.executable))
        cls.contract = json.loads(
            (ROOT / "tests" / "cli-contract.json").read_text(encoding="utf-8")
        )
        if cls.contract.get("schema") != 1 or not cls.contract.get("cases"):
            raise RuntimeError("tests/cli-contract.json must be schema:1 with cases")

    def assert_case(self, case):
        result = subprocess.run(
            [os.fspath(self.executable), *case["args"]],
            capture_output=True, timeout=60,
        )
        self.assertEqual(result.returncode, case["exitCode"], msg=case["args"])
        if "stdoutPattern" not in case:
            self.assertEqual(result.stdout.decode("utf-8"), case.get("stdout", ""),
                             msg=case["args"])
        if "stderrPattern" not in case:
            self.assertEqual(result.stderr.decode("utf-8"), case.get("stderr", ""),
                             msg=case["args"])
        if "stdoutPattern" in case:
            self.assertRegex(result.stdout.decode("utf-8"), case["stdoutPattern"])
        if "stderrPattern" in case:
            self.assertRegex(result.stderr.decode("utf-8"), case["stderrPattern"])

    def test_contract_cases(self):
        for case in self.contract["cases"]:
            with self.subTest(args=case["args"]):
                self.assert_case(case)

    def test_contract_has_success_and_failure_vectors(self):
        cases = self.contract["cases"]
        self.assertTrue(any(c["exitCode"] == 0 and c["args"] != ["--version"] for c in cases))
        self.assertTrue(any(c["exitCode"] != 0 for c in cases))


class ModelConversionTests(unittest.TestCase):
    """Real image-to-SVG conversion; requires the ~4 GB GGUF model pair.

    CI does not provide the model, so this is skipped there with an explicit
    reason; the released CLI assets and the 4D host acceptance exercise the
    real conversion on machines that hold the model.
    """

    model_dir = ROOT / "models"

    @classmethod
    def setUpClass(cls):
        if os.environ.get("TEST_CLI_LANGUAGE") == "none":
            raise unittest.SkipTest("CLI toolchains disabled by TEST_CLI_LANGUAGE=none")
        cls.llm = cls.model_dir / "Unlimited-SVG-Q8_0.gguf"
        cls.mmproj = cls.model_dir / "mmproj-Unlimited-SVG-F16.gguf"
        if not (cls.llm.is_file() and cls.mmproj.is_file()):
            raise unittest.SkipTest(
                "model pair not present under models/; conversion evidence requires it"
            )
        cls.executable = executable_path(native_target())
        if not cls.executable.is_file():
            raise unittest.SkipTest("built CLI executable is missing")

    def test_converts_fixture_image(self):
        fixture = ROOT / "tests" / "fixtures" / "svg-fixture.png"
        self.assertTrue(fixture.is_file(), "tests/fixtures/svg-fixture.png is required")
        with tempfile.TemporaryDirectory(prefix="svg-convert ") as scratch:
            output = Path(scratch) / "converted.svg"
            command = [
                os.fspath(self.executable),
                "-m", os.fspath(self.llm),
                "--mmproj", os.fspath(self.mmproj),
                "--image", os.fspath(fixture),
                "-p", "SVG:", "-c", "32768", "-n", "30000",
                "--temp", "0.6", "--no-mmproj-offload", "-ngl", "999",
                "--no-warmup", "--jinja",
            ]
            result = subprocess.run(command, capture_output=True, timeout=3600)
            self.assertEqual(result.returncode, 0, msg=result.stderr.decode("utf-8")[-2000:])
            stdout = result.stdout.decode("utf-8")
            match = SVG_PATTERN.search(stdout)
            self.assertIsNotNone(match, "stdout must contain a complete <svg>...</svg>")
            svg = match.group()
            ET.fromstring(svg)  # raises on malformed XML
            output.write_text(svg, encoding="utf-8")
            self.assertGreater(len(svg), 100)


if __name__ == "__main__":
    unittest.main()
