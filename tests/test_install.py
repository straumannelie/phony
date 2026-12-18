import shutil
import subprocess
from pathlib import Path

import pytest

from phony_data.appdb.check import check_installed
from phony_data.appdb.install import (
    FIX,
    checksum_path,
    expected_digest,
    file_digest,
    install_catalogue,
    installed_database,
)
from phony_data.export.check import CheckResult

SCRIPT = Path(__file__).resolve().parent.parent / "ios" / "verify_catalogue.sh"


@pytest.fixture
def ios(tmp_path: Path) -> Path:
    directory = tmp_path / "repository" / "ios"
    directory.mkdir(parents=True)
    shutil.copy2(SCRIPT, directory / SCRIPT.name)
    return directory


def _verify(ios: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run([str(ios / SCRIPT.name)], cwd=ios.parent.parent, capture_output=True, text=True, check=False)


def test_install_copies_the_database_and_writes_its_digest(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    _, database = built_catalogue
    installed = install_catalogue(database, ios)
    assert installed.database == ios / "Phony" / "Phony" / "Resources" / "phony_catalogue.sqlite"
    assert installed.digest == file_digest(database) == expected_digest(ios)
    assert checksum_path(ios).read_text(encoding="utf-8") == (
        f"{installed.digest}  Phony/Phony/Resources/phony_catalogue.sqlite\n"
    )
    result = CheckResult()
    check_installed(database, ios, result)
    assert dict(result.errors) == {}
    assert dict(result.notes) == {}


def test_the_script_accepts_the_installed_database(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    installed = install_catalogue(built_catalogue[1], ios)
    run = _verify(ios)
    assert run.returncode == 0, run.stderr
    assert run.stdout == f"Catalogue checked: {installed.digest}\n"


def test_the_script_fails_on_a_missing_database(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    install_catalogue(built_catalogue[1], ios)
    installed_database(ios).unlink()
    run = _verify(ios)
    assert run.returncode == 1
    assert "is missing" in run.stderr
    assert f"`{FIX}`" in run.stderr


def test_the_script_fails_on_a_different_database(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    install_catalogue(built_catalogue[1], ios)
    with installed_database(ios).open("ab") as handle:
        handle.write(b"x")
    run = _verify(ios)
    assert run.returncode == 1
    assert "does not match ios/catalogue.sha256" in run.stderr
    assert f"`{FIX}`" in run.stderr


def test_the_script_fails_without_a_valid_checksum_file(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    install_catalogue(built_catalogue[1], ios)
    checksum_path(ios).write_text("not a digest\n", encoding="utf-8")
    assert "does not start with a SHA-256 digest" in _verify(ios).stderr
    checksum_path(ios).unlink()
    run = _verify(ios)
    assert run.returncode == 1
    assert "ios/catalogue.sha256 is missing" in run.stderr


def test_the_check_reports_a_stale_installation(built_catalogue: tuple[Path, Path], ios: Path) -> None:
    _, database = built_catalogue
    install_catalogue(database, ios)
    checksum_path(ios).write_text(f"{'0' * 64}  Phony/Phony/Resources/phony_catalogue.sqlite\n", encoding="utf-8")
    with installed_database(ios).open("ab") as handle:
        handle.write(b"x")
    result = CheckResult()
    check_installed(database, ios, result)
    assert set(result.errors) == {"installed_catalogue_checksum", "installed_catalogue_copy"}
