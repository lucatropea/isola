// Crea dist/Isola-win32-x64: npm run package (dentro app/)
const fs = require('node:fs')
const path = require('node:path')
const { pathToFileURL } = require('node:url')

const root = path.join(__dirname, '..')

async function main() {
  const { packager } = await import(pathToFileURL(path.join(root, 'app/node_modules/@electron/packager/dist/index.js')))
  const [folder] = await packager({
    dir: path.join(root, 'app'),
    out: path.join(root, 'dist'),
    overwrite: true,
    platform: 'win32',
    arch: 'x64',
    name: 'Isola',
    executableName: 'Isola',
    asar: true,
    // L'app non ha dipendenze: node_modules contiene solo gli strumenti per costruirla.
    prune: false,
    ignore: [/^\/node_modules($|\/)/, /^\/bin($|\/)/, /^\/package-lock\.json$/, /make_icons\.py$/],
    icon: path.join(root, 'app/assets/icon.ico'),
    extraResource: [path.join(root, 'app/bin/isola-media.exe')],
    win32metadata: { CompanyName: 'Isola', FileDescription: 'Isola', ProductName: 'Isola' },
  })
  // Solo italiano e inglese: il pacchetto pesa molto meno.
  const locales = path.join(folder, 'locales')
  for (const file of fs.readdirSync(locales)) if (!['it.pak', 'en-US.pak'].includes(file)) fs.rmSync(path.join(locales, file))
  fs.copyFileSync(path.join(root, 'LEGGIMI.txt'), path.join(folder, 'LEGGIMI.txt'))
  // Serve al comando di reinstallazione per controllare di avere la versione giusta.
  fs.writeFileSync(path.join(folder, 'versione.txt'), require('../app/package.json').version)
  console.log(folder)
}

main().catch((error) => { console.error(error); process.exit(1) })
