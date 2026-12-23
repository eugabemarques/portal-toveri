# Avisos do Portal: configuração no SharePoint e no Power Automate

Guia para quem vai configurar o quadro de avisos (TI ou administrativo). Depois de pronto:

- **Quem está no grupo de publicadores** vê o botão **+ Novo aviso** no portal e publica, agenda ou exclui avisos ali mesmo, sem entrar no SharePoint.
- **Todos** veem um pop-up com cada aviso novo e clicam em **Li e estou ciente**. Cada ciência fica registrada.
- **Aniversários** são cadastrados pelo mesmo botão, no dia certo e, se quiser, repetindo todo ano.
- **O Power Automate** avisa todos pelo Teams e por e-mail quando um aviso entra no ar e manda ao RH, toda segunda-feira, um relatório em PDF de quem deu ciência.

Enquanto o SharePoint não estiver configurado, o portal continua lendo o arquivo `avisos.json`, só para leitura, sem pop-up. Fora do Azure, ao abrir o arquivo no próprio computador, tudo funciona com dados de exemplo salvos só no navegador.

---

## Jeito automático: script `infra/configurar-avisos.ps1`

Os itens 1 a 4 abaixo podem ser feitos por um script, sem entrar no SharePoint. Ele cria o grupo, o site **Portal TOVERI** (`/sites/PortalTOVERI`), as duas listas com as colunas, o índice e as permissões, e preenche o `index.html`. Pode ser rodado mais de uma vez: o que já existe é reaproveitado.

**Antes, uma vez só:**
1. Um administrador aprova o aplicativo **Portal TOVERI - Configuração** (ID `d2663390-247c-48ad-b47d-c2a2c0be0dfb`, permissão delegada `AllSites.FullControl` do SharePoint): entra.microsoft.com → Aplicativos → Registros de aplicativo → o aplicativo → Permissões de APIs → **Conceder consentimento do administrador**. A permissão vale só enquanto a pessoa está logada e não dá acesso a nada que ela já não tenha.
2. Azure CLI logado na TOVERI: `az login --tenant 874641cf-fce4-4923-b71f-a1d725541626`.

**Rodar** (no Windows PowerShell, na pasta `infra`):
```powershell
.\configurar-avisos.ps1 -WhatIf     # só mostra o que faria
.\configurar-avisos.ps1 -Publicadores pessoa@toveri.com.br -LeitoresCiencias rh@toveri.com.br
```
- `-Publicadores`: quem pode publicar avisos (quem roda o script entra sempre).
- `-LeitoresCiencias`: quem do RH vê as ciências de todo mundo.

O script pede um login por código no navegador. Depois de rodar, siga do item 5 em diante. Terminada a configuração, o aplicativo de configuração pode ser excluído.

---

## 1. Grupo de publicadores

1. No **Microsoft 365 admin center** (ou no **Microsoft Entra**), crie um grupo de segurança ou do Microsoft 365, por exemplo **Portal - Publicadores**.
2. Adicione as pessoas que poderão publicar avisos.
3. Anote o **ID do objeto** do grupo (Entra → Grupos → o grupo → *ID do objeto*).

Para incluir ou tirar alguém dos publicadores depois, basta mudar a pessoa de grupo. O portal não precisa ser alterado.

## 2. Lista de avisos: `AvisosPortal`

Escolha o site do SharePoint que vai guardar as listas (por exemplo, a intranet ou o site do RH) e crie uma **lista em branco** chamada exatamente **AvisosPortal**.

Crie as colunas abaixo com **estes nomes exatos**, sem acento e sem espaço. Se quiser um nome mais amigável, renomeie a coluna **depois de criada**: o nome interno, que é o que o portal usa, não muda.

| Coluna | Tipo | Observação |
|---|---|---|
| Title | (já existe) | Título do aviso |
| Texto | Várias linhas de texto | Texto simples, sem formatação |
| Categoria | Uma linha de texto | RH, Segurança, Sistemas… |
| Tipo | Uma linha de texto | `Aviso` ou `Aniversario` (o portal preenche) |
| Fixado | Sim/Não | Padrão: Não |
| PublicarEm | Data e hora | Marque **incluir hora** |
| ExpiraEm | Data e hora | Opcional: quando o aviso sai do ar |
| Aniversariante | Uma linha de texto | Só para aniversários |
| Setor | Uma linha de texto | Só para aniversários |
| RepetirAnual | Sim/Não | Padrão: Não |
| Notificado | Sim/Não | Padrão: **Não**. Usada pelo Power Automate |

**Permissões da lista** (Configurações da lista → Permissões desta lista → *Parar de herdar permissões*):
- **Todos, exceto usuários externos:** Leitura
- **Portal - Publicadores:** Editar
- **Dono da conta que roda os fluxos** (item 6): Editar

## 3. Lista de ciências: `CienciasPortal`

Crie outra lista em branco chamada exatamente **CienciasPortal**:

| Coluna | Tipo | Observação |
|---|---|---|
| Title | (já existe) | O portal grava o título do aviso |
| AvisoId | Uma linha de texto | ID do aviso na lista AvisosPortal |
| Email | Uma linha de texto | E-mail de quem deu ciência |
| Nome | Uma linha de texto | Nome de quem deu ciência |

A data e a hora da ciência ficam na coluna padrão **Criado**.

Ajustes desta lista:
1. **Índice:** Configurações da lista → *Colunas indexadas* → *Criar um novo índice* → **Email**. O portal procura as ciências de cada pessoa por essa coluna.
2. **Cada pessoa só vê as próprias ciências:** Configurações da lista → *Configurações avançadas* → *Permissões de nível de item*:
   - Acesso de leitura: **Ler itens que foram criados pelo usuário**
   - Criar e editar: **Criar itens e editar itens que foram criados pelo usuário**
3. **Permissões:** pare de herdar e dê a **Todos, exceto usuários externos** a permissão **Colaborar**. O RH e a conta dos fluxos precisam de **Controle total** (ou *Gerenciar listas*) para ver as ciências de todo mundo.

## 4. Configurar o portal

No `index.html`, preencha a constante `SHAREPOINT`:

```js
const SHAREPOINT={
  site:"toveri77.sharepoint.com:/sites/NOME-DO-SITE",   // endereço do site do item 2
  avisos:"AvisosPortal",
  ciencias:"CienciasPortal",
  publicadores:"00000000-0000-0000-0000-000000000000" // ID do grupo do item 1
};
```

## 5. Permissão no Azure

No registro do app do portal (Azure → App registrations → o app → *API permissions*), adicione a permissão **delegada** do Microsoft Graph:

- `Sites.ReadWrite.All`: ler os avisos, publicar e excluir (só para quem a lista permite) e registrar as ciências.

Inclua `Sites.ReadWrite.All` também nos parâmetros de login do App Service (item 3 da hospedagem no README) e peça ao TI a aprovação para a empresa.

Essa permissão **não dá acesso a mais nada** além do que a pessoa já pode fazer no SharePoint. Quem não está no grupo de publicadores não consegue criar nem excluir avisos, mesmo tentando por fora do portal.

Verificar se a pessoa está no grupo de publicadores usa a permissão `User.Read`, que o login já pede.

---

## 6. Fluxos do Power Automate

Os três fluxos usam só conectores padrão do Microsoft 365 (SharePoint, Teams, Outlook, OneDrive e Grupos do Office 365), **sem licença premium**. Crie todos com uma mesma conta, de preferência uma conta de serviço do RH ou do administrativo, que tenha acesso às duas listas (itens 2 e 3).

Em todos eles, o endereço do portal entra na mensagem como link. Troque `https://ENDERECO-DO-PORTAL` pelo endereço real.

### Fluxo A: notificar avisos publicados (Teams + e-mail)

Também cobre os avisos agendados: eles são notificados quando chega a hora.

1. **Gatilho:** *Recorrência*, a cada **15 minutos**.
2. **SharePoint → Obter itens:** lista `AvisosPortal`, com a **Consulta de filtro**:
   ```
   Notificado eq 0 and Tipo eq 'Aviso' and PublicarEm le '@{utcNow()}'
   ```
3. **Aplicar a cada** item:
   1. **Microsoft Teams → Postar mensagem em um chat ou canal**, postando como *Bot de fluxo* no canal escolhido (por exemplo *Geral*):
      ```
      📢 Novo aviso: <b>@{items('Aplicar_a_cada')?['Title']}</b><br>
      @{items('Aplicar_a_cada')?['Texto']}<br><br>
      <a href="https://ENDERECO-DO-PORTAL">Abra o portal e confirme a leitura</a>
      ```
   2. **Office 365 Outlook → Enviar um email (V2)** para a lista de distribuição de todos os funcionários. Use como assunto `Novo aviso: @{items('Aplicar_a_cada')?['Title']}` e o mesmo texto como corpo.
   3. **SharePoint → Atualizar item:** mesmo item, com **Notificado = Sim**.

### Fluxo B: aniversários do dia (Teams + e-mail)

1. **Gatilho:** *Recorrência*, **todo dia às 08:00**, no fuso *(UTC-03:00) Brasília*.
2. **SharePoint → Obter itens:** lista `AvisosPortal`, com o filtro `Tipo eq 'Aniversario'`.
3. **Aplicar a cada** item → **Condição** com a expressão abaixo **igual a** `true`:
   ```
   and(
     equals(formatDateTime(convertFromUtc(items('Aplicar_a_cada')?['PublicarEm'],'E. South America Standard Time'),'MM-dd'),
            formatDateTime(convertFromUtc(utcNow(),'E. South America Standard Time'),'MM-dd')),
     or(equals(items('Aplicar_a_cada')?['RepetirAnual'],true),
        equals(formatDateTime(convertFromUtc(items('Aplicar_a_cada')?['PublicarEm'],'E. South America Standard Time'),'yyyy'),
               formatDateTime(convertFromUtc(utcNow(),'E. South America Standard Time'),'yyyy')))
   )
   ```
4. **Se sim:** poste no Teams e envie o e-mail como no fluxo A, com o título (`Feliz aniversário, …!`) e o texto do item.

### Fluxo C: relatório semanal de ciência em PDF para o RH

1. **Gatilho:** *Recorrência* **semanal, segunda-feira às 08:00** (fuso de Brasília). A frequência pode ser trocada à vontade.
2. **SharePoint → Obter itens:** lista `AvisosPortal`, com o filtro abaixo para os avisos publicados nos últimos 60 dias:
   ```
   Tipo eq 'Aviso' and PublicarEm le '@{utcNow()}' and PublicarEm ge '@{addDays(utcNow(),-60)}'
   ```
3. **SharePoint → Obter itens:** lista `CienciasPortal`. Em *Mostrar opções avançadas*, use **Contagem superior = 5000**.
4. **Grupos do Office 365 → Listar membros do grupo:** o grupo com **todos os funcionários**, que é quem deveria dar ciência.
5. **Inicializar variável** `Html` (Cadeia de caracteres):
   ```html
   <html><head><meta charset="utf-8"><style>
   body{font-family:Arial,sans-serif;font-size:12px}h1{font-size:18px}h2{font-size:14px;margin-top:24px}
   table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccc;padding:4px 6px;text-align:left}
   </style></head><body><h1>Relatório de ciência dos avisos: @{formatDateTime(convertFromUtc(utcNow(),'E. South America Standard Time'),'dd/MM/yyyy')}</h1>
   ```
6. **Aplicar a cada** aviso (saída do passo 2):
   1. **Filtrar matriz** `Confirmaram`: origem = itens de `CienciasPortal`; condição `item()?['AvisoId']` **é igual a** `@{string(items('Aplicar_a_cada')?['ID'])}`.
   2. **Selecionar** `EmailsConfirmados`: origem = `Confirmaram`; modo texto, mapear `toLower(item()?['Email'])`.
   3. **Filtrar matriz** `Pendentes`: origem = membros do grupo (passo 4); condição em modo avançado:
      ```
      @not(contains(body('EmailsConfirmados'), toLower(item()?['mail'])))
      ```
   4. **Selecionar** `TabelaConfirmaram`: origem = `Confirmaram`; colunas **Nome** = `item()?['Nome']` e **Data** = `formatDateTime(convertFromUtc(item()?['Created'],'E. South America Standard Time'),'dd/MM/yyyy HH:mm')`.
   5. **Criar tabela HTML** a partir de `TabelaConfirmaram`.
   6. **Selecionar** `TabelaPendentes`: origem = `Pendentes`; coluna **Nome** = `item()?['displayName']`.
   7. **Criar tabela HTML** a partir de `TabelaPendentes`.
   8. **Acrescentar à variável de cadeia de caracteres** `Html`:
      ```html
      <h2>@{items('Aplicar_a_cada')?['Title']}</h2>
      <p>Publicado em @{formatDateTime(convertFromUtc(items('Aplicar_a_cada')?['PublicarEm'],'E. South America Standard Time'),'dd/MM/yyyy')}.
      <b>@{length(body('Confirmaram'))}</b> confirmaram · <b>@{length(body('Pendentes'))}</b> pendentes.</p>
      <h3>Confirmaram</h3>@{body('Criar_tabela_HTML')}
      <h3>Pendentes</h3>@{body('Criar_tabela_HTML_2')}
      ```
7. **Acrescentar à variável** `Html`: `</body></html>`.
8. **OneDrive for Business → Criar arquivo:** pasta `/Relatorios-Portal`, nome `ciencia.html`, conteúdo = variável `Html`.
9. **OneDrive for Business → Converter arquivo** (usando o caminho): o arquivo criado, com destino **PDF**.
10. **Office 365 Outlook → Enviar um email (V2)** para o e-mail do RH:
    - Assunto: `Relatório de ciência dos avisos – @{formatDateTime(convertFromUtc(utcNow(),'E. South America Standard Time'),'dd/MM/yyyy')}`
    - Anexo: nome `Relatorio-ciencia-@{formatDateTime(utcNow(),'yyyy-MM-dd')}.pdf`, conteúdo = *Conteúdo do arquivo* do passo 9.
11. **OneDrive for Business → Excluir arquivo:** o `ciencia.html` do passo 8.

Os nomes `Aplicar_a_cada`, `Criar_tabela_HTML` e outros são os que o Power Automate dá às ações. Se você renomear alguma ação, ajuste as expressões com o novo nome.

---

## 7. Teste final

1. Uma pessoa do grupo de publicadores abre o portal, vê **+ Novo aviso** e publica um aviso de teste.
2. Em até 15 minutos chegam a mensagem no Teams e o e-mail (fluxo A).
3. Outra pessoa abre o portal, vê o pop-up e clica em **Li e estou ciente**. A ciência aparece na lista `CienciasPortal`.
4. Rode o fluxo C manualmente (*Testar → Manualmente*) e confira o PDF no e-mail do RH.
5. Cadastre um aniversário para hoje e rode o fluxo B manualmente.
6. Exclua o aviso de teste pelo **✕** no portal.
