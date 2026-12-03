"""Deploy a built image to the container app and verify the revision it serves, without printing credentials."""
import argparse
import json
import os
import shutil
import subprocess
import time
import urllib.request

p=argparse.ArgumentParser();p.add_argument('--group',required=True);p.add_argument('--app',required=True)
p.add_argument('--image',required=True,help='ghcr.io/.../pokerfill-ai-diagnostics:<git commit>');args=p.parse_args()
python=os.getenv('AZURE_CLI_PYTHON')
cli=[python,'-m','azure.cli'] if python else [shutil.which('az') or 'az']
def az(*arguments):
    result=subprocess.run([*cli,*arguments,'--output','json'],capture_output=True,text=True,
                          env={**os.environ,'AZURE_EXTENSION_USE_DYNAMIC_INSTALL':'yes_without_prompt'})
    if result.returncode:raise RuntimeError('Azure deployment operation failed; inspect Azure deployment logs')
    return json.loads(result.stdout)

revision=args.image.rsplit(':',1)[1]
app=az('containerapp','update','--resource-group',args.group,'--name',args.app,'--image',args.image)
url='https://'+app['properties']['configuration']['ingress']['fqdn']
deadline=time.monotonic()+600
while time.monotonic()<deadline:
    try:
        with urllib.request.urlopen(url+'/health',timeout=60) as response:data=json.load(response)
        if data.get('status')=='ready' and data.get('revision')==revision:
            print(f'Verified Azure revision {revision[:12]}: {url}',flush=True)
            break
    except (OSError,ValueError):pass
    time.sleep(10)
else:raise RuntimeError('Azure did not serve the expected revision before the verification deadline')
