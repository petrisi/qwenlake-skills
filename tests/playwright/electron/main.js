const { app, BrowserWindow } = require("electron");
app.whenReady().then(() => {
  const w = new BrowserWindow({ width: 600, height: 300, webPreferences: { contextIsolation: true } });
  w.loadURL("data:text/html," + encodeURIComponent('<h1>Notes</h1><label>Title <input></label><button onclick="document.querySelector(\'p\').textContent=\'Saved \'+document.querySelector(\'input\').value">Save</button><p role="status"></p>'));
});
app.on("window-all-closed", () => app.quit());
