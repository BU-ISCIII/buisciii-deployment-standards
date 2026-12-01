"""Verify documentation generated for service repositories."""

import json
from pathlib import Path
import unittest

from scripts.scaffold import (
    documentation_template_values,
    normalized_services,
    rendered_artifacts,
)


ROOT = Path(__file__).resolve().parents[1]


class ScaffoldDocumentationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.config = json.loads(
            (ROOT / "tests/fixtures/mixed_project.json").read_text(
                encoding="utf-8"
            )
        )
        self.config.update(
            APP_VERSION="0.0.0",
            PYTHON_VERSION="3.12",
            TIMEZONE="Europe/Madrid",
        )

    def test_external_service_repository_is_listed_and_cloned(self) -> None:
        self.config["SERVICES"]["api"]["REPOSITORY_URL"] = (
            "https://example.invalid/example-api.git"
        )

        artifacts = dict(rendered_artifacts(self.config))
        leame = artifacts[Path("LEAME.md")].decode("utf-8")

        self.assertIn("example-orchestrator/", leame)
        self.assertIn(
            "example-api/               # Clone Git dependencia `api` y configuracion protegida",
            leame,
        )
        service_clone_commands = documentation_template_values(self.config)[
            "SERVICE_REPOSITORY_CLONES"
        ]
        self.assertIn(service_clone_commands, leame)
        self.assertIn(
            "git clone https://example.invalid/example-api.git example-api\n"
            "cd example-api\n"
            "git checkout <revision-aprobada-api>\n"
            "cd ..",
            service_clone_commands,
        )

    def test_project_without_service_repository_keeps_single_clone(self) -> None:
        values = documentation_template_values(self.config)

        self.assertEqual(values["SERVICE_REPOSITORY_CLONES"], "")
        self.assertIn(
            "└── example-orchestrator/               # Clone Git principal y configuracion protegida",
            values["CHECKOUT_DIRECTORIES_TREE"],
        )

    def test_service_repository_url_is_not_allowed_for_main_checkout(self) -> None:
        self.config["SERVICES"]["web"]["REPOSITORY_URL"] = (
            "https://example.invalid/example-web.git"
        )

        with self.assertRaisesRegex(ValueError, "requires a BUILD_CONTEXT"):
            normalized_services(self.config)

    def test_service_repository_requires_sibling_build_context(self) -> None:
        self.config["SERVICES"]["api"]["BUILD_CONTEXT"] = "../../example-api"
        self.config["SERVICES"]["api"]["REPOSITORY_URL"] = (
            "https://example.invalid/example-api.git"
        )

        with self.assertRaisesRegex(ValueError, "must be a sibling path"):
            normalized_services(self.config)


if __name__ == "__main__":
    unittest.main()
