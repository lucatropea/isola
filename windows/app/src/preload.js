'use strict'
const { contextBridge, ipcRenderer } = require('electron')

// Le finestre possono solo mandare e ricevere questi messaggi: niente accesso al computer.
contextBridge.exposeInMainWorld('bridge', {
  send: (name, value) => ipcRenderer.send('ui', name, value),
  on: (name, handler) => ipcRenderer.on(name, (_event, value) => handler(value)),
})
