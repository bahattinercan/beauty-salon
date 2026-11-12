// customer_app yatay şerit kaydırma denetimi (HScroll düzeltmesi).
// Şeritler fare tekerleği ve fare sürüklemesiyle hareket ediyor mu?
const fs = require('fs');
const AT = fs.readFileSync('C:/Users/bahat/AppData/Local/Temp/cust_at.txt', 'utf8').trim();
const RT = fs.readFileSync('C:/Users/bahat/AppData/Local/Temp/cust_rt.txt', 'utf8').trim();
const OUT = 'screenshots/customer_app/hscroll-';
const APP = 'http://localhost:8090/';

module.exports = [
  { type: 'viewport', w: 500, h: 820, dsf: 2 },
  { type: 'goto', url: APP + 'manifest.json', wait: 2000 },
  {
    type: 'seed',
    pairs: {
      access_token: AT,
      refresh_token: RT,
      onboarding_seen: 'true',
      app_theme: 'light',
    },
  },
  { type: 'goto', url: APP, wait: 18000 },
  { type: 'shot', out: OUT + '01-before.png', label: 'before' },

  // 1) Kategori şeridi: dikey tekerlek yatay kaydırmaya çevrilmeli
  { type: 'wheel', x: 250, y: 410, dy: 240, wait: 1500 },
  { type: 'shot', out: OUT + '02-categories-wheel.png', label: 'categories wheel' },

  // 2) Salon şeridi: dikey tekerlek
  { type: 'wheel', x: 250, y: 680, dy: 320, wait: 1500 },
  { type: 'shot', out: OUT + '03-salons-wheel.png', label: 'salons wheel' },

  // 3) Salon şeridi: fareyle sürükleme
  { type: 'drag', x: 400, y: 680, dx: -220, dy: 0, wait: 1500 },
  { type: 'shot', out: OUT + '04-salons-drag.png', label: 'salons drag' },

  { type: 'diag', label: 'hscroll' },
];
