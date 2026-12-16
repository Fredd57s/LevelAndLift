import argparse
import os
from progress.adapters.config import Settings
from progress.adapters.database import Database, migrate
from progress.adapters.legacy import import_legacy

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["migrate", "import-legacy"])
    args = parser.parse_args()
    settings = Settings.load()
    if args.command == "migrate":
        migrate(settings.migration_url)
        print("Migraciones de Progreso verificadas")
    else:
        source = os.environ.get("LEGACY_DATABASE_URL", "")
        if not source:
            raise ValueError("Configura LEGACY_DATABASE_URL de solo lectura")
        db = Database(settings.database_url)
        db.open()
        try:
            print("Importación confirmada:", import_legacy(db, source))
        finally:
            db.close()

if __name__ == "__main__":
    main()
