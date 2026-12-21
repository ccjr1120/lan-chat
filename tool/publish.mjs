// Run on the signing Mac after the tag workflow: node tool/publish.mjs <run-id>
// Requires gh, Java 17 and APKSIGNER_JAR. Private keys stay outside the repo.
import {execFileSync} from 'node:child_process';
import {createHash, createPrivateKey, createPublicKey, sign, verify} from 'node:crypto';
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {join} from 'node:path';

const repo = 'ccjr1120/lan-chat';
const run = process.argv[2];
const [,version,build] = readFileSync('pubspec.yaml','utf8').match(/^version: (\d+\.\d+\.\d+)\+(\d+)$/m);
const tag = 'v' + version;
const out = 'dist/' + tag;
const staging = join(out, 'artifacts');
const keys = join(homedir(), '.local/share/lan-chat/signing');
const command = (tool,...args) => execFileSync(tool,args,{encoding:'utf8'}).trim();
const gh = (...args) => command('gh',...args);
const api = path => JSON.parse(gh('api', 'repos/' + repo + '/' + path));
const apkSigner = (...args) => command('java','-jar',process.env.APKSIGNER_JAR,...args);
const digest = path => createHash('sha256').update(readFileSync(path)).digest('hex');
const assert = (ok, message) => { if (!ok) throw new Error(message); };
assert(/^\d+$/.test(run), 'Expected a release workflow run id');
const workflow = api('actions/runs/' + run);
assert(workflow.head_sha === command('git','rev-parse',tag+'^{}') &&
  workflow.head_sha === command('git','rev-parse','HEAD') &&
  workflow.head_branch === tag && workflow.conclusion === 'success', 'Release run mismatch');
assert(api('releases/latest').tag_name === tag, 'Not the latest release');
mkdirSync(staging, {recursive:true});
const files = ['android.apk','windows-x64-setup.exe','macos-arm64.dmg'].map(s => 'lan-chat-'+tag+'-'+s);
const [apk,setup,dmg] = files;
for (const [platform,name] of [['android',apk],['windows-x64',setup]]) {
  console.log('Downloading',name);
  const dir = join(staging,run,platform);
  if (!existsSync(join(dir,name))) gh('run','download',run,'-n',platform,'-D',dir,'-R',repo);
}
const dmgPath = join(out,dmg);
gh('release','download',tag,'-p',dmg,'-D',out,'--clobber','-R',repo);
const remote = () => new Map(api('releases/tags/'+tag).assets.map(a=>[a.name,a.digest]));
assert(remote().get(dmg) === 'sha256:'+digest(dmgPath),'Mac asset mismatch');
const apkPath = join(out,apk);
apkSigner('sign','--ks',join(keys,'android.p12'),'--ks-type','PKCS12','--ks-pass',
  'file:'+join(keys,'android.pass'),'--v4-signing-enabled','false','--out',apkPath,join(staging,run,'android',apk));
assert(apkSigner('verify','--print-certs',apkPath).includes(
  'Signer #1 certificate SHA-256 digest: 1337b502ce96a3c65d385fbcfc4ca82e9e4a5fc5371daa1d6f04d5cec85274e5'),
  'Android signing certificate mismatch');
console.log('Verified Android signing certificate');
writeFileSync(join(out,setup),readFileSync(join(staging,run,'windows-x64',setup)));
const manifest = {app:'com.lanchat.lanChat', version, build:Number(build)};
for (const name of [apk,setup]) {
  const bytes = readFileSync(join(out,name));
  manifest[name.slice(('lan-chat-'+tag+'-').length)] = {
    size:bytes.length,sha256:createHash('sha256').update(bytes).digest('hex')
  };
}
const key = createPrivateKey(readFileSync(join(keys,'updates.pem')));
const pub = createPublicKey(key);
const pub64 = Buffer.from(pub.export({format:'jwk'}).x,'base64url').toString('base64');
assert(readFileSync('lib/updates/signed_update.dart','utf8').includes(pub64),'Unexpected signing key');
const payload = Buffer.from(JSON.stringify(manifest));
const signature = sign(null,payload,key);
assert(verify(null,payload,pub,signature),'Invalid manifest signature');
writeFileSync(join(out,'updates.json'),JSON.stringify({
  payload:payload.toString('base64'),signature:signature.toString('base64')
}));
writeFileSync(join(out,'SHA256SUMS.txt'),files.map(name=>digest(join(out,name))+'  '+name+'\n').join(''));
for (const name of [setup,apk,'SHA256SUMS.txt','updates.json']) {
  const expected = 'sha256:'+digest(join(out,name));
  if (remote().get(name) !== expected) {
    console.log('Publishing',name);
    gh('release','upload',tag,join(out,name),'--clobber','-R',repo);
  }
  assert(remote().get(name) === expected,'Remote digest mismatch for '+name);
  console.log('Verified',name);
}
gh('release','edit',tag,'--title','LAN Chat '+tag,'--notes-file','releases/'+tag+'.md','-R',repo);
console.log(api('releases/tags/'+tag).html_url);
