const express = require('express');
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const { execFile } = require('child_process');
const AdmZip = require('adm-zip');
require('dotenv').config();

const app = express();
const uploadsDir = path.resolve(process.env.WORK_DIR || './work', 'uploads');
fs.mkdirSync(uploadsDir, { recursive: true });
const upload = multer({
  dest: uploadsDir,
  limits: { fileSize: 512 * 1024 * 1024 }
});

const PORT = process.env.PORT || 8080;
const BUNDLETOOL_JAR = process.env.BUNDLETOOL_JAR || './bundletool/bundletool-all-1.15.6.jar';
const WORK_DIR = path.resolve(process.env.WORK_DIR || './work');
const SIGNING_ENABLED = String(process.env.SIGNING_ENABLED || 'true') === 'true';
const KEYSTORE_PATH = process.env.KEYSTORE_PATH || './keystore/debug.keystore';
const KEY_ALIAS = process.env.KEY_ALIAS || 'androiddebugkey';
const KEYSTORE_PASSWORD = process.env.KEYSTORE_PASSWORD || 'android';
const KEY_PASSWORD = process.env.KEY_PASSWORD || 'android';

fs.mkdirSync(WORK_DIR, { recursive: true });

app.post('/convert', upload.single('file'), async (req, res) => {
  const mode = (req.body.mode || 'universal').toLowerCase();
  if (!req.file) return res.status(400).json({ error: 'file is required (.aab)' });

  const aabPath = req.file.path;
  try {
    if (mode === 'universal') {
      // bundletool build-apks --mode=universal → extract universal.apk
      const apksPath = path.join(WORK_DIR, `out_${Date.now()}.apks`);
      const args = [
        '-jar', BUNDLETOOL_JAR,
        'build-apks',
        `--bundle=${aabPath}`,
        `--output=${apksPath}`,
        '--mode=universal'
      ];
      if (SIGNING_ENABLED) {
        args.push(
          `--ks=${KEYSTORE_PATH}`,
          `--ks-pass=pass:${KEYSTORE_PASSWORD}`,
          `--ks-key-alias=${KEY_ALIAS}`,
          `--key-pass=pass:${KEY_PASSWORD}`
        );
      } else {
        args.push('--ks=');
      }
      await execp('java', args);

      const zip = new AdmZip(apksPath);
      const entries = zip.getEntries();
      const uni = entries.find(e => /universal\.apk$/i.test(e.entryName));
      if (!uni) return res.status(500).json({ error: 'universal.apk not found in .apks' });
      const outApk = path.join(WORK_DIR, `universal_${Date.now()}.apk`);
      fs.writeFileSync(outApk, uni.getData());
      res.setHeader('Content-Type', 'application/vnd.android.package-archive');
      res.setHeader('Content-Disposition', 'attachment; filename="universal.apk"');
      fs.createReadStream(outApk).pipe(res).on('close', () => cleanup([aabPath, apksPath, outApk]));
      return;
    }

    if (mode === 'splits') {
      const apksPath = path.join(WORK_DIR, `out_${Date.now()}.apks`);
      const args = [
        '-jar', BUNDLETOOL_JAR,
        'build-apks',
        `--bundle=${aabPath}`,
        `--output=${apksPath}`
      ];
      if (SIGNING_ENABLED) {
        args.push(
          `--ks=${KEYSTORE_PATH}`,
          `--ks-pass=pass:${KEYSTORE_PASSWORD}`,
          `--ks-key-alias=${KEY_ALIAS}`,
          `--key-pass=pass:${KEY_PASSWORD}`
        );
      } else {
        args.push('--ks=');
      }
      await execp('java', args);
      res.setHeader('Content-Type', 'application/octet-stream');
      res.setHeader('Content-Disposition', 'attachment; filename="output.apks"');
      fs.createReadStream(apksPath).pipe(res).on('close', () => cleanup([aabPath, apksPath]));
      return;
    }

    return res.status(400).json({ error: 'unknown mode, expected universal|splits' });
  } catch (e) {
    console.error(e);
    cleanup([aabPath]);
    return res.status(500).json({ error: String(e.message || e) });
  }
});

app.get('/health', (req, res) => res.json({ ok: true }));

const HOST = process.env.HOST || '127.0.0.1';
app.listen(PORT, HOST, () => console.log(`AAB converter listening on ${HOST}:${PORT}`));

function execp(cmd, args) {
  return new Promise((resolve, reject) => {
    const child = execFile(cmd, args, { cwd: process.cwd(), windowsHide: true }, (err, stdout, stderr) => {
      if (err) return reject(new Error(stderr || stdout || String(err)));
      resolve({ stdout, stderr });
    });
  });
}

function cleanup(paths) {
  for (const p of paths) {
    try { fs.unlinkSync(p); } catch {}
  }
}










