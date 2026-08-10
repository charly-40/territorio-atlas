import random
import string

def generate_token():

    chars = string.ascii_uppercase + string.digits

    def block():
        return "".join(random.choice(chars) for _ in range(4))

    return f"ATLAS-{block()}-{block()}-{block()}"