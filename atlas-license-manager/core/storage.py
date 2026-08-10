import json
import os
import shutil
from datetime import datetime

BASE = os.path.dirname(os.path.dirname(__file__))
FILE = os.path.join(BASE, "data", "licenses.json")
BACKUP = os.path.join(BASE, "data", "licenses_backup.json")


def load():

    try:
        with open(FILE, "r", encoding="utf8") as f:
            return json.load(f)
    except:
        return {"licenses": []}


def save(data):

    if os.path.exists(FILE):
        shutil.copy(FILE, BACKUP)

    with open(FILE, "w", encoding="utf8") as f:
        json.dump(data, f, indent=4)


def get_licenses():

    data = load()
    return data.get("licenses", [])