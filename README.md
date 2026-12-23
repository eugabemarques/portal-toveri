# Portal TOVERI

Página inicial que reúne os sistemas internos da TOVERI (Gestão de Pessoas, Gestão de Tarefas, Almoxarifado e Comercial) em um só lugar, com login pela conta Microsoft.

## Arquivos
- `index.html`: o portal completo (menu lateral, painel inicial e toda a lógica)
- `avisos.json`: avisos de exemplo, usados fora do Azure (e no Azure se a constante `GESTAO` ficar vazia)
- `tarefas.html`: Gestão de Tarefas, os quadros de tarefas das equipes (protótipo)
- `icones/`: logo da TOVERI (`toveri.svg`) e logos oficiais do Microsoft 365 usados nos atalhos
- `imagens/`: fundo do tema claro

Todos esses arquivos e as pastas `icones` e `imagens` precisam ficar juntos na mesma pasta.

## O que o portal tem
- **Menu lateral expansível** com os sistemas e o status de cada um (no ar / em desenvolvimento)
- **Temas claro e escuro**: segue o tema do computador até a pessoa escolher pelo botão no topo (a escolha fica salva no navegador)
- **Saudação** com o primeiro nome de quem fez login
- **Avisos** com filtro por categoria, aviso fixado e etiqueta "Novo"
  - os avisos e aniversários são cadastrados no **Gestão de Pessoas**, no menu **Comunicados** (só Acesso total): publicar na hora ou agendar, definir quando sai do ar, fixar no topo, aniversários com opção de repetir todo ano
  - **pop-up** com cada aviso novo e botão **Li e estou ciente**; cada ciência fica registrada no Gestão de Pessoas, que mostra quem já confirmou (com impressão/PDF)
  - botão **Gerenciar** no bloco de Avisos, só para quem tem Acesso total no Gestão de Pessoas
- **Tarefas** do Microsoft To Do: ver, concluir e adicionar tarefas
- **E-mail**: quantidade de não lidos e os últimos e-mails
- **Agenda de hoje**: reuniões do Outlook, com botão para entrar no Teams
- **Atalhos**: editáveis pelo lápis (adicionar, editar, remover e reordenar) e salvos na conta de cada pessoa
- **Personalizar**: cada pessoa reorganiza, oculta e redimensiona os blocos só para a própria conta

## Gestão de Tarefas (protótipo)
Página `tarefas.html`, no mesmo visual do portal, onde as equipes organizam as tarefas em quadros, listas e cartões. Abre pelo item **Gestão de Tarefas** do menu lateral do portal, na mesma aba, e tem o mesmo menu para voltar ao início ou ir aos outros sistemas.
- **Quadros** de um setor, entre setores ou pessoais, com modelos prontos (Básico, Admissão de colaborador, Preparação de embarque, Planejamento da semana)
- **Listas e cartões** que se arrastam, com prazo, responsáveis, etiquetas, checklists, comentários, anexos por link e histórico
- **Coluna Urgentes**: reúne os cartões com a etiqueta "Urgente" e os atrasados
- **Calendário, tabela, busca, filtros e automações**

**Situação atual:** começa com um único quadro, **Como usar**, em que cada cartão explica uma função. Os dados são de exemplo e ficam salvos só no navegador de cada pessoa. A privacidade dos quadros é uma demonstração, sem bloqueio real. Não cadastrar informações reais.

**Próxima etapa:** login Microsoft, quadros de setor em listas do SharePoint com permissão por grupo e quadros pessoais no OneDrive de cada pessoa. No código, a leitura e a gravação estão concentradas no objeto `banco`.

## Como atualizar
- **Sistemas:** no `index.html`, na lista `SISTEMAS`, preencha o `url` e mude o `status` para `"on"` quando o sistema for publicado. Endereços `https://…` abrem em outra aba; páginas do próprio portal, como `tarefas.html`, na mesma aba. A lista `SISTEMAS` do `tarefas.html` repete a do `index.html`: altere as duas.
- **Atalhos padrão da empresa:** lista `ATALHOS` no `index.html`. O campo `i` é o arquivo do logo, na pasta `icones`.
- **Layout padrão do painel:** constante `PADRAO` no `index.html`.
- **Avisos:** no Gestão de Pessoas, menu **Comunicados**. O endereço do Gestão de Pessoas fica na constante `GESTAO` do `index.html`; lá, a App Setting `Toveri__PortalOrigens` precisa ter o endereço do portal, senão o navegador bloqueia a leitura. O portal manda o token Microsoft de quem está logado, e o Gestão de Pessoas confere a conta no Microsoft Graph (só contas da TOVERI). O `avisos.json` (campos `data`, `categoria`, `titulo`, `texto` e, opcional, `fixado`) fica só como exemplo fora do Azure.

## Hospedagem (Azure App Service)
1. Publicar `index.html`, `tarefas.html`, `avisos.json` e as pastas `icones` e `imagens` no App Service.
2. Em **Autenticação**, adicionar o provedor **Microsoft** e exigir login.
3. Ativar o **armazenamento de token** e incluir as permissões do Microsoft Graph nos parâmetros de login.
4. No registro do app, adicionar as permissões (delegadas) do Microsoft Graph:
   - `Calendars.Read`: agenda
   - `Mail.ReadBasic`: e-mails não lidos (só assunto e remetente)
   - `Tasks.ReadWrite`: tarefas do To Do
   - `Files.ReadWrite.AppFolder`: salvar o painel personalizado e os atalhos de cada pessoa no OneDrive dela
   - `User.Read`: nome e e-mail de quem está logado (também usado pelo Gestão de Pessoas para conferir quem deu ciência nos avisos)
   - `offline_access`: renovar o acesso sem pedir login de novo (incluir também nos parâmetros de login)
5. Pedir ao administrador de TI que aprove essas permissões para a empresa, se necessário.

Fora do Azure (por exemplo, abrindo o arquivo direto no computador), o portal mostra dados de exemplo. No Azure, se o login ou as permissões falharem, ele mostra uma mensagem no lugar dos dados.
