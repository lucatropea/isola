// Prova su un Windows vero: copie fatte da un'altra app, dati privati, incolla e sospensione.
// Da windows/: app\node_modules\electron\dist\electron.exe test\windows.js
const { execFileSync } = require('node:child_process')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { app, clipboard } = require('electron')
app.setPath('userData', fs.mkdtempSync(path.join(os.tmpdir(), 'isola-prova-')))
const main = require('../app/src/main')

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const powershell = (script) => execFileSync('powershell.exe', ['-NoProfile', '-STA', '-Command', script], { encoding: 'utf8' })
const results = []
const check = (name, value) => { results.push([!!value, name]) }
/** Copia un testo da un altro programma, con eventuali formati in più. */
async function copy(text, ...formats) {
  powershell(`Add-Type -AssemblyName System.Windows.Forms
    $data = New-Object System.Windows.Forms.DataObject
    $data.SetText('${text}')
    ${formats.map(([name, bytes]) => `$data.SetData('${name}', (New-Object System.IO.MemoryStream(,[byte[]](${bytes}))))`).join('\n')}
    [System.Windows.Forms.Clipboard]::SetDataObject($data, $true)`)
  await wait(1500)
}
const texts = () => main.clips.view().map((item) => item.text ?? 'immagine')

app.whenReady().then(async () => {
  try {
    await wait(4000)
    await copy('prima copia')
    await copy('password uno', ['ExcludeClipboardContentFromMonitorProcessing', '0,0,0,0'])
    await copy('password due', ['CanIncludeInClipboardHistory', '0,0,0,0'])
    await copy('seconda copia', ['CanIncludeInClipboardHistory', '1,0,0,0'])
    check(`appunti veri, senza password: ${JSON.stringify(texts())}`, texts().join('|') === 'seconda copia|prima copia')
    powershell(`Add-Type -AssemblyName System.Windows.Forms, System.Drawing
      [System.Windows.Forms.Clipboard]::SetImage((New-Object System.Drawing.Bitmap 64, 32))`)
    await wait(1500)
    check(`immagine: ${JSON.stringify(main.clips.view()[0]?.size)}`, main.clips.view()[0]?.size === '64 × 32')
    main.handlers.clip(main.clips.view()[2].id)
    await wait(1200)
    check('un clic ricopia', powershell('Get-Clipboard').trim() === 'prima copia')
    check('e torna in cima, una volta sola', texts().join('|') === 'prima copia|immagine|seconda copia')
    main.handlers.clip(main.clips.view()[1].id)
    await wait(1200)
    check('un clic ricopia l\'immagine', powershell('Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Clipboard]::GetImage().Width').trim() === '64')
    await clipboard.writeText('testo per il gobbo')
    await main.handlers.paste()
    check('incolla nel gobbo', main.settings.text === 'testo per il gobbo')

    const requests = () => execFileSync('powercfg.exe', ['/requests'], { encoding: 'utf8' })
    main.handlers.awake()
    await wait(800)
    check('caffè: Windows resta sveglio', /electron\.exe/i.test(requests()))
    main.setWidget('coffee', false)
    await wait(800)
    check('widget spento: Windows può dormire', !/electron\.exe/i.test(requests()))
    main.setWidget('clipboard', false)
    await copy('non lo deve vedere')
    check('appunti spenti', texts().length === 0)
  } catch (error) {
    check(`errore: ${error.stack}`, false)
  }
  // electron.exe non scrive sempre sulla console: il risultato va in un file.
  fs.writeFileSync(process.env.RESULT, results.map(([ok, name]) => `${ok ? 'ok ' : 'NO '} ${name}`).join('\n'))
  app.exit(results.every(([ok]) => ok) ? 0 : 1)
})
