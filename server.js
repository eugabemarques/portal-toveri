// Servidor do Portal TOVERI (Node, sem dependências).
// - Entrega as páginas (index.html, tarefas.html, ícones e imagens).
// - Guarda a Gestão de Tarefas para toda a empresa: /api/tarefas.
// Quem é a pessoa vem do login Microsoft do App Service (Easy Auth), nos cabeçalhos X-MS-CLIENT-PRINCIPAL*.
// Fora do Azure (teste no computador) a pessoa é "teste@local".
"use strict";
const http = require("http"), fs = require("fs"), path = require("path");

const RAIZ = __dirname;
const PORTA = process.env.PORT || 8080;
// /home é o disco permanente do App Service (sobrevive a reinícios e publicações).
const DADOS = process.env.TAREFAS_DIR || (process.env.WEBSITE_SITE_NAME ? "/home/data/tarefas" : path.join(RAIZ, ".dados-tarefas"));
const ARQ = path.join(DADOS, "estado.json");
const SETORES = ["adm", "amb", "hse", "qc", "man"];
const CORES = ["azul", "ciano", "rosa", "roxo", "verde", "vermelho", "laranja", "cinza"];
const TIPOS = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml", ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".ico": "image/x-icon", ".css": "text/css; charset=utf-8" };
// Só estes arquivos e pastas são entregues (o servidor e os dados nunca).
const PUBLICOS = /^\/(index\.html|tarefas\.html|avisos\.json|(icones|imagens)\/[\w\-. ]+)$/;

// ---------- Dados ----------
fs.mkdirSync(DADOS, { recursive: true });
let E = { v: 1, pessoas: [], quadros: [] };
try { E = JSON.parse(fs.readFileSync(ARQ, "utf8")); } catch (e) { /* primeiro uso */ }
let gravando = Promise.resolve();
function gravar() {
  const txt = JSON.stringify(E);
  gravando = gravando.then(() => new Promise(ok => {
    const tmp = ARQ + ".tmp";
    fs.writeFile(tmp, txt, err => {
      if (err) { console.error("Tarefas: erro ao gravar", err); return ok(); }
      fs.rename(tmp, ARQ, err2 => { if (err2) console.error("Tarefas: erro ao gravar", err2); ok(); });
    });
  }));
}
// Uma cópia por dia, guardando as últimas 30.
function copiaDoDia() {
  try {
    const d = new Date().toISOString().slice(0, 10), alvo = path.join(DADOS, `copia-${d}.json`);
    if (!fs.existsSync(alvo) && fs.existsSync(ARQ)) fs.copyFileSync(ARQ, alvo);
    fs.readdirSync(DADOS).filter(f => /^copia-\d{4}-\d\d-\d\d\.json$/.test(f)).sort().slice(0, -30).forEach(f => fs.unlinkSync(path.join(DADOS, f)));
  } catch (e) { console.error("Tarefas: erro na cópia do dia", e); }
}
copiaDoDia(); setInterval(copiaDoDia, 6 * 3600e3);

// ---------- Quem está usando ----------
function quem(req) {
  const email = String(req.headers["x-ms-client-principal-name"] || "").toLowerCase().trim();
  if (!email) return process.env.WEBSITE_SITE_NAME ? null : { id: "teste@local", n: "Teste" };
  let n = "";
  try {
    const p = JSON.parse(Buffer.from(String(req.headers["x-ms-client-principal"] || ""), "base64").toString("utf8"));
    n = ((p.claims || []).find(c => c.typ === "name") || {}).val || "";
  } catch (e) { /* sem nome */ }
  return { id: email, n: n || email.split("@")[0] };
}
const pessoa = id => E.pessoas.find(p => p.id === id);
// Mesma regra da página: o dono sempre vê; os demais conforme a privacidade do quadro.
const ve = (q, p) => !!p && (q.dono === p.id || q.vis === "todos" || (q.vis === "setores" && (q.sets || []).includes(p.s)));

// ---------- HTTP ----------
function json(res, cod, obj) { res.writeHead(cod, { "Content-Type": TIPOS[".json"], "Cache-Control": "no-store" }); res.end(JSON.stringify(obj)); }
function corpo(req) {
  return new Promise((ok, falha) => {
    let t = "", n = 0;
    req.on("data", c => { n += c.length; if (n > 5e6) { falha(new Error("grande")); req.destroy(); } else t += c; });
    req.on("end", () => { try { ok(t ? JSON.parse(t) : {}); } catch (e) { falha(e); } });
    req.on("error", falha);
  });
}
function visao(eu) {
  return { eu: eu.id, pessoas: E.pessoas.map(({ id, n, s, c }) => ({ id, n, s, c })), quadros: E.quadros.filter(q => ve(q, eu)) };
}

async function api(req, res, rota) {
  const u = quem(req);
  if (!u) return json(res, 401, { erro: "Entre com a conta Microsoft." });
  let eu = pessoa(u.id), novo = false;
  if (!eu) { eu = { id: u.id, n: u.n, s: "", c: CORES[E.pessoas.length % CORES.length] }; E.pessoas.push(eu); novo = true; gravar(); }
  else if (u.n && eu.n !== u.n && !u.n.includes("@")) { eu.n = u.n; gravar(); }

  if (rota === "/api/tarefas" && req.method === "GET") return json(res, 200, { ...visao(eu), novo });

  if (rota === "/api/tarefas/eu" && req.method === "PUT") {
    const b = await corpo(req);
    if (b.s !== undefined) { if (!SETORES.includes(b.s)) return json(res, 400, { erro: "Setor inválido." }); eu.s = b.s; }
    gravar(); return json(res, 200, visao(eu));
  }

  const m = rota.match(/^\/api\/tarefas\/quadros\/([\w-]{1,40})$/);
  if (m) {
    const i = E.quadros.findIndex(q => q.id === m[1]), atual = E.quadros[i];
    if (req.method === "DELETE") {
      if (!atual) return json(res, 200, { ok: true });
      if (atual.dono !== eu.id) return json(res, 403, { erro: "Só quem criou o quadro pode excluir." });
      E.quadros.splice(i, 1); gravar(); return json(res, 200, { ok: true });
    }
    if (req.method === "PUT") {
      const q = await corpo(req);
      if (!q || q.id !== m[1] || !Array.isArray(q.listas) || !Array.isArray(q.cards)) return json(res, 400, { erro: "Quadro inválido." });
      if (atual) {
        if (!ve(atual, eu)) return json(res, 403, { erro: "Sem acesso a este quadro." });
        // Alguém salvou antes: devolve a versão de lá para a página juntar.
        if ((q._v || 0) !== (atual._v || 0)) return json(res, 409, { erro: "conflito", quadro: atual });
        if (atual.dono !== eu.id) { q.dono = atual.dono; q.vis = atual.vis; q.sets = atual.sets; }
      } else q.dono = eu.id;
      q._v = (atual?._v || 0) + 1; q._em = Date.now(); q._por = eu.id;
      if (atual) E.quadros[i] = q; else E.quadros.push(q);
      gravar(); return json(res, 200, { _v: q._v });
    }
  }
  json(res, 404, { erro: "Não encontrado." });
}

http.createServer(async (req, res) => {
  try {
    const rota = decodeURIComponent(new URL(req.url, "http://x").pathname);
    if (rota.startsWith("/api/")) return await api(req, res, rota);
    const f = rota === "/" ? "/index.html" : rota;
    if (!PUBLICOS.test(f)) { res.writeHead(404); return res.end("Não encontrado"); }
    fs.readFile(path.join(RAIZ, f), (err, buf) => {
      if (err) { res.writeHead(404); return res.end("Não encontrado"); }
      res.writeHead(200, { "Content-Type": TIPOS[path.extname(f).toLowerCase()] || "application/octet-stream",
        "Cache-Control": f.endsWith(".html") || f.endsWith(".json") ? "no-cache" : "public, max-age=86400" });
      res.end(buf);
    });
  } catch (e) {
    console.error(e);
    if (!res.headersSent) json(res, e.message === "grande" ? 413 : 500, { erro: "Erro no servidor." });
  }
}).listen(PORTA, () => console.log("Portal TOVERI no ar na porta", PORTA, "· dados em", DADOS));
