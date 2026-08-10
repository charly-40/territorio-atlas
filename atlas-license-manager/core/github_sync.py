import requests
import base64
import json

class GithubSync:

    def __init__(self, config):

        self.repo = config["github_repo"]
        self.file = config["github_file"]
        self.token = config["github_token"]

    def download(self):

        url = f"https://api.github.com/repos/{self.repo}/contents/{self.file}"

        r = requests.get(url)

        data = r.json()

        content = base64.b64decode(data["content"])

        return json.loads(content)

    def upload(self, data, sha):

        url = f"https://api.github.com/repos/{self.repo}/contents/{self.file}"

        encoded = base64.b64encode(json.dumps(data).encode()).decode()

        payload = {
            "message": "update licenses",
            "content": encoded,
            "sha": sha
        }

        headers = {"Authorization": f"token {self.token}"}

        requests.put(url, headers=headers, json=payload)