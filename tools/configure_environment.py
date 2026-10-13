"""Configure public endpoints only. Never creates cloud projects or stores server keys."""
import argparse, base64, json, subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('environment',choices=['staging','production'])
parser.add_argument('--project-ref',required=True)
parser.add_argument('--public-key',required=True)
args=parser.parse_args()
import re
assert re.fullmatch(r'[a-z]{20}',args.project_ref), 'Invalid project reference'
if not args.public_key.startswith('sb_publishable_'):
    try:
        segment=args.public_key.split('.')[1]
        claims=json.loads(base64.urlsafe_b64decode(segment+'='*(-len(segment)%4)))
        assert claims['role']=='anon' and claims['ref']==args.project_ref
    except Exception:raise SystemExit('Use the public anon/publishable key for this project, never service_role or secret.')
p=ROOT/'config/environments/registry.json';registry=json.loads(p.read_text())
assert all(v['project_ref']!=args.project_ref for k,v in registry.items() if k!=args.environment), 'Do not share a project between environments'
url=f'https://{args.project_ref}.supabase.co'
registry[args.environment]={'url':url,'project_ref':args.project_ref,'status':'configured'}
p.write_text(json.dumps(registry,indent=2)+'\n')
(ROOT/f'config/{args.environment}.local.json').write_text(json.dumps({'APP_ENV':args.environment,'SUPABASE_URL':url,'SUPABASE_ANON_KEY':args.public_key},indent=2)+'\n')
subprocess.run(['python3',str(ROOT/'tools/generate_environment_registry.py')],check=True)
print(f'{args.environment}: public configuration written. Deploy migrations explicitly to this separate project.')
