from datetime import datetime
from core.storage import load, save
from core.token_generator import generate_token

def create_license(empresa, expires):

    data = load()
    licenses = data.get("licenses", [])

    token = generate_token()

    new_license = {
        "token": token,
        "device_id": "",
        "expires": expires,
        "active": True,
        "empresa": empresa,
        "created": datetime.today().strftime("%Y-%m-%d")
    }

    licenses.append(new_license)

    data["licenses"] = licenses
    save(data)

    return token


def batch_create(qty, empresa, expires):

    tokens = []

    for _ in range(qty):
        tokens.append(create_license(empresa, expires))

    return tokens


def activate(token, device):

    data = load()

    for lic in data["licenses"]:
        if lic["token"] == token:
            lic["device_id"] = device

    save(data)


def revoke(token):

    data = load()

    for lic in data["licenses"]:
        if lic["token"] == token:
            lic["active"] = False

    save(data)


def update(token, empresa, expires):

    data = load()

    for lic in data["licenses"]:
        if lic["token"] == token:
            lic["empresa"] = empresa
            lic["expires"] = expires

    save(data)