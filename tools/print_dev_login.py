"""Run manually to view the two development logins; never commit this output."""
import json
from pathlib import Path
p=Path(__file__).resolve().parents[1]/'config/dev-accounts.local.json'
for index,login in enumerate(json.loads(p.read_text()),1):
    print(f'Compte de développement {index}:\nEmail : {login["email"]}\nMot de passe : {login["password"]}\n')
