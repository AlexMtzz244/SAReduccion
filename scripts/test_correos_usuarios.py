import os
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import correos_usuarios


class OracleError(Exception):
    pass


class FakeDriver:
    Error = OracleError

    def __init__(self, responses):
        self.responses = list(responses)
        self.calls = []

    def connect(self, **kwargs):
        self.calls.append(kwargs)
        response = self.responses.pop(0)
        if isinstance(response, Exception):
            raise response
        return response


def oracle_error(code):
    error = OracleError()
    error.args = (SimpleNamespace(code=code),)
    return error


class LoadAppPasswordTests(unittest.TestCase):
    def test_reads_password_from_root_env_file(self):
        with tempfile.TemporaryDirectory() as directory:
            env_file = Path(directory) / ".env"
            env_file.write_text(
                "OTHER=value\nORACLE_APP_PASSWORD=clave-local! # comentario\n",
                encoding="utf-8",
            )
            with patch.object(correos_usuarios, "ENV_FILE", env_file):
                with patch.dict(os.environ, {}, clear=True):
                    self.assertEqual(
                        correos_usuarios.load_app_password(), "clave-local!"
                    )

    def test_env_file_password_takes_precedence_over_environment(self):
        with tempfile.TemporaryDirectory() as directory:
            env_file = Path(directory) / ".env"
            env_file.write_text("ORACLE_APP_PASSWORD=archivo\n", encoding="utf-8")
            with patch.object(correos_usuarios, "ENV_FILE", env_file):
                with patch.dict(
                    os.environ, {"ORACLE_APP_PASSWORD": "entorno"}, clear=True
                ):
                    self.assertEqual(
                        correos_usuarios.load_app_password(), "archivo"
                    )

    def test_does_not_use_environment_when_env_file_has_no_password(self):
        with tempfile.TemporaryDirectory() as directory:
            env_file = Path(directory) / ".env"
            env_file.write_text("OTHER=value\n", encoding="utf-8")
            with patch.object(correos_usuarios, "ENV_FILE", env_file):
                with patch.dict(
                    os.environ, {"ORACLE_APP_PASSWORD": "entorno"}, clear=True
                ):
                    self.assertIsNone(correos_usuarios.load_app_password())


class ConnectToOracleTests(unittest.TestCase):
    def test_retries_with_hidden_prompt_after_invalid_password(self):
        connection = object()
        driver = FakeDriver([oracle_error(1017), connection])
        with patch.object(correos_usuarios, "load_app_password", return_value="incorrecta"):
            with patch.object(
                correos_usuarios.getpass, "getpass", return_value="correcta"
            ) as prompt:
                result = correos_usuarios.connect_to_oracle(
                    driver, "SA_REDUCCION", "dsn"
                )

        self.assertIs(result, connection)
        self.assertEqual(prompt.call_count, 1)
        self.assertEqual(driver.calls[0]["password"], "incorrecta")
        self.assertEqual(driver.calls[1]["password"], "correcta")

    def test_does_not_prompt_for_non_authentication_errors(self):
        driver = FakeDriver([oracle_error(12541)])
        with patch.object(correos_usuarios, "load_app_password", return_value="clave"):
            with patch.object(correos_usuarios.getpass, "getpass") as prompt:
                with self.assertRaises(OracleError):
                    correos_usuarios.connect_to_oracle(
                        driver, "SA_REDUCCION", "dsn"
                    )

        prompt.assert_not_called()


if __name__ == "__main__":
    unittest.main()
