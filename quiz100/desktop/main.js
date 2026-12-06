/* تطبيق سطح المكتب (Electron): يشغّل الخادم المحلي داخلياً ويفتح شاشة المسابقة في نافذة مستقلة. */
'use strict';
const { app, BrowserWindow, Menu, shell } = require('electron');
const path = require('path');
const { start } = require('./server');

let win;
async function createWindow() {
  let info;
  try {
    info = await start({ root: path.join(__dirname, 'web'), quiet: true });
  } catch (e) {
    // المنفذ مستخدم (نسخة أخرى تعمل): نفتح عليها مباشرة
    info = { url: 'http://localhost:' + (process.env.PORT || 8100) };
  }
  win = new BrowserWindow({
    width: 1400, height: 860, minWidth: 900, minHeight: 600,
    backgroundColor: '#120a2e', title: 'من سيربح 100 ريال', autoHideMenuBar: true,
    webPreferences: { contextIsolation: true }
  });
  Menu.setApplicationMenu(null);
  win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('before-input-event', (e, input) => {
    if (input.type === 'keyDown' && input.key === 'F11') win.setFullScreen(!win.isFullScreen());
    if (input.type === 'keyDown' && input.key === 'F12') win.webContents.toggleDevTools();
  });
  win.loadURL(info.url);
}
app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
