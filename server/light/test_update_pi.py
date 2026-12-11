import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

try:
    import update_pi
except ModuleNotFoundError as error:
    if error.name != 'fcntl':
        raise
    raise unittest.SkipTest('Updater uses Linux file locks') from error


class RollbackTest(unittest.TestCase):
    def test_bad_release_restores_original_database_and_image(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            env, db = path/"env", path/"state.db"
            env.write_text("LIGHT_IMAGE=local/schulpult-light:old\n")
            with sqlite3.connect(db) as con:
                con.execute("CREATE TABLE sample (name TEXT)")
                con.execute("INSERT INTO sample VALUES ('original')")
            calls = []
            def switch(*args):
                calls.append(args)
                if args[0] == "up" and "schulpult-light-v0.1.0" in env.read_text():
                    with sqlite3.connect(db) as con:
                        con.execute("UPDATE sample SET name='migration'")
            with patch.multiple(update_pi, STACK=path, STATE=path, DB=db, ENV=env), \
                 patch.object(update_pi,"latest",return_value=((0,1,0),"schulpult-light-v0.1.0",{})), \
                 patch.object(update_pi,"download"), patch.object(update_pi,"call",return_value="linux/arm64"), \
                 patch.object(update_pi,"healthy",side_effect=[False,True]), patch.object(update_pi,"compose",side_effect=switch):
                with self.assertRaisesRegex(RuntimeError, "did not become healthy"):
                    update_pi.install()
            self.assertEqual(env.read_text(), "LIGHT_IMAGE=local/schulpult-light:old\n")
            with sqlite3.connect(db) as con:
                self.assertEqual(con.execute("SELECT name FROM sample").fetchone()[0], "original")
            self.assertEqual(calls, [("stop","light"),("up","-d","--no-deps","light")]*2)
            self.assertEqual((path/"failed-release").read_text().strip(), "schulpult-light-v0.1.0")
