// Smoke test REAL (navegador Edge/Chromium de Windows) contra el laboratorio WSL. No usa mocks.
//   node live-smoke.mjs            (usa playwright-core de ..\spa-appadministration\node_modules)
// Variables: LAB_PW_ROOT (ruta con node_modules/playwright-core), LAB_BROWSER_CHANNEL (msedge|chrome, defecto msedge),
//            LAB_ADMIN_PASSWORD (o ~/.lab-server/credentials.txt), LAB_PORT (7443, panel)
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

const root = process.env.LAB_PW_ROOT ?? 'D:/server/spa-appadministration';
const { chromium } = createRequire(join(root, 'package.json'))('playwright-core');
const port = process.env.LAB_PORT ?? '7443';
const ADMIN = `https://lab.localtest.me:${port}`;
const LIBRERIA_PORT = process.env.LAB_LIBRERIA_PORT ?? '9443';
const LIBRERIA = `https://lab.localtest.me:${LIBRERIA_PORT}`;
let password = process.env.LAB_ADMIN_PASSWORD;
if (!password) {
  const cred = readFileSync(join(homedir(), '.lab-server', 'credentials.txt'), 'utf8');
  password = /^panel_admin_password=(.*)$/m.exec(cred)?.[1];
}
const results = [];
const check = async (name, fn) => {
  try { await fn(); results.push(['OK  ', name]); } catch (e) { results.push(['FAIL', `${name}: ${String(e.message).split('\n')[0]}`]); }
};
const expectTrue = (cond, msg) => { if (!cond) throw new Error(msg); };

const browser = await chromium.launch({ channel: process.env.LAB_BROWSER_CHANNEL ?? 'msedge', headless: true });
const context = await browser.newContext({ ignoreHTTPSErrors: true, locale: 'es-ES', viewport: { width: 1440, height: 1000 } });

function watch(page, label) {
  const problems = [];
  page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource/.test(m.text())) problems.push(m.text()); });
  page.on('pageerror', e => problems.push(e.message));
  return problems;
}

// ---------------------------------------------------------------- panel de administracion
{
  const page = await context.newPage();
  const problems = watch(page, 'panel');
  await check('panel: login con contraseña errónea es rechazado', async () => {
    await page.goto(ADMIN + '/');
    await page.getByLabel('Contraseña de administración').fill('incorrecta-lab');
    await page.getByRole('button', { name: 'Entrar', exact: true }).click();
    await page.getByRole('alert').waitFor({ timeout: 10000 });
  });
  await check('panel: login correcto muestra el resumen', async () => {
    await page.getByLabel('Contraseña de administración').fill(password);
    await page.getByRole('button', { name: 'Entrar', exact: true }).click();
    await page.getByRole('heading', { name: 'Resumen', level: 1 }).waitFor({ timeout: 15000 });
  });
  await check('panel: listado de aplicaciones (libreria y appadministration)', async () => {
    await page.goto(ADMIN + '/apps');
    await page.getByRole('heading', { name: 'Aplicaciones', level: 1 }).waitFor({ timeout: 10000 });
    await page.getByRole('link', { name: /Librería Punto Aparte/ }).waitFor({ timeout: 10000 });
    await page.getByRole('link', { name: /Administración de aplicaciones/ }).waitFor({ timeout: 10000 });
  });
  await check('panel: logs en vivo de libreria:pro (SSE a traves de Caddy)', async () => {
    await page.goto(ADMIN + '/logs?deployment=libreria:pro');
    const log = page.getByRole('log', { name: 'Salida de logs' });
    await log.locator('.log-line').first().waitFor({ timeout: 20000 });
  });
  await check('panel: apagar y encender PRE desde Entornos', async () => {
    await page.goto(ADMIN + '/environments');
    const pre = page.getByRole('region', { name: /PRE Preproducción/ });
    await pre.waitFor({ timeout: 10000 });
    const apagar = pre.getByRole('button', { name: 'Apagar PRE' });
    if (await apagar.isVisible() && (await apagar.getAttribute('aria-disabled')) !== 'true') {
      await apagar.click();
      await page.getByRole('dialog').getByRole('button', { name: 'Apagar PRE' }).click();
      await page.getByText('Completada: Apagar PRE').first().waitFor({ timeout: 240000 });
    }
    await pre.getByRole('button', { name: 'Encender PRE' }).click();
    await page.getByText('Completada: Encender PRE').first().waitFor({ timeout: 300000 });
    await pre.getByText('Activo').first().waitFor({ timeout: 20000 });
  });
  await check('panel: consola sin errores', async () => expectTrue(problems.length === 0, problems.join(' | ')));
  await page.close();
}

// ---------------------------------------------------------------- SPA de la libreria (PRO)
{
  const page = await context.newPage();
  const problems = watch(page, 'libreria');
  const stamp = `LAB-${Date.now()}`;
  await check('libreria: operario y alta de cliente', async () => {
    await page.goto(LIBRERIA + '/#/');
    await page.getByLabel('Nombre del operario').fill('Operario Lab');
    await page.getByRole('button', { name: 'Continuar' }).click();
    await page.locator('.workspace').waitFor({ timeout: 15000 });
    await page.goto(LIBRERIA + '/#/clientes');
    await page.getByRole('button', { name: 'Nuevo cliente' }).click();
    await page.getByLabel('Nombre', { exact: true }).fill(`Cliente ${stamp}`);
    await page.getByRole('button', { name: 'Crear cliente' }).click();
    await page.getByRole('heading', { level: 1 }).filter({ hasText: `Cliente ${stamp}` }).waitFor({ timeout: 15000 });
  });
  await check('libreria: ingreso en caja (recarga 20) y consumo 2,50', async () => {
    await page.goto(LIBRERIA + '/#/');
    await page.getByRole('combobox').fill(stamp);
    await page.getByRole('option', { name: new RegExp(`Cliente ${stamp}`) }).click();
    await page.getByTestId('balance').filter({ hasText: '0,00' }).waitFor({ timeout: 10000 });
    await page.getByRole('radio', { name: 'Recarga' }).click();
    await page.getByLabel('Importe', { exact: true }).fill('20');
    await page.getByRole('button', { name: /^Recargar/ }).click();
    await page.getByTestId('balance').filter({ hasText: '20,00' }).waitFor({ timeout: 10000 });
    await page.getByRole('radio', { name: 'Consumo' }).click();
    await page.getByLabel('Importe', { exact: true }).fill('2,50');
    await page.getByRole('button', { name: /^Cobrar/ }).click();
    await page.getByTestId('balance').filter({ hasText: '17,50' }).waitFor({ timeout: 10000 });
  });
  await check('libreria: consola sin errores', async () => expectTrue(problems.length === 0, problems.join(' | ')));
  await page.close();
}

await browser.close();
for (const [s, n] of results) console.log(s, n);
process.exit(results.some(r => r[0] === 'FAIL') ? 1 : 0);