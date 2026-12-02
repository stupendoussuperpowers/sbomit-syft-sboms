import importlib.util
import os
import subprocess
import sys
import venv
from pathlib import Path


ROOT = Path(__file__).resolve().parent
BUILD_DIR = ROOT / ".build"
BUILD_VENV = BUILD_DIR / "build-venv"
GENERATED = ROOT / "src" / "conditional_dependency_demo" / "_selected.py"


def venv_python() -> Path:
    if sys.platform == "win32":
        return BUILD_VENV / "Scripts" / "python.exe"
    return BUILD_VENV / "bin" / "python"


def pip_env() -> dict[str, str]:
    env = os.environ.copy()
    env["PIP_NO_CACHE_DIR"] = "1"
    env["PIP_DISABLE_PIP_VERSION_CHECK"] = "1"
    return env


def main() -> None:
    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    venv.EnvBuilder(with_pip=True, clear=True).create(BUILD_VENV)
    python = venv_python()

    subprocess.check_call(
        [
            str(python),
            "-m",
            "pip",
            "install",
            "--no-cache-dir",
            "--disable-pip-version-check",
            "build",
            "setuptools>=68",
        ],
        env=pip_env(),
    )
    subprocess.check_call(
        [
            str(python),
            "-m",
            "pip",
            "install",
            "--no-cache-dir",
            "--disable-pip-version-check",
            "-r",
            str(ROOT / "requirements.txt"),
        ],
        env=pip_env(),
    )

    selected = subprocess.check_output(
        [
            str(python),
            "-c",
            "\n".join(
                [
                    "import importlib.util",
                    "names = ['idna', 'colorama', 'importlib_metadata']",
                    "for name in names:",
                    "    print(f'{name}={importlib.util.find_spec(name) is not None}')",
                ]
            ),
        ],
        text=True,
    ).splitlines()

    GENERATED.write_text(
        "\n".join(
            [
                '"""Generated during the package build."""',
                "SELECTED = {",
                *[f'    "{line.split("=")[0]}": {line.split("=")[1]},' for line in selected],
                "}",
                "",
            ]
        ),
        encoding="utf-8",
    )

    subprocess.check_call(
        [str(python), "-m", "build", "--wheel", "--no-isolation", str(ROOT)],
        cwd=str(BUILD_DIR),
        env=pip_env(),
    )


if __name__ == "__main__":
    main()
