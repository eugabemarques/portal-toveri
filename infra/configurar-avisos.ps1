<#
.SYNOPSIS
  Configura os avisos do Portal TOVERI no SharePoint (o que o AVISOS-SHAREPOINT.md descreve nos itens 1 a 4).

.DESCRIPTION
  Faz, de forma automática:
    1. Cria o grupo de segurança "Portal - Publicadores" (quem pode publicar avisos) e inclui as pessoas indicadas.
    2. Cria o site de comunicação "Portal TOVERI" (/sites/PortalTOVERI), se ainda não existir.
    3. Cria a lista AvisosPortal com as colunas; todos leem, o grupo de publicadores edita.
    4. Cria a lista CienciasPortal com as colunas e o índice em Email; todos registram ciência e cada um vê só
       as próprias; quem for indicado em -LeitoresCiencias (RH) vê todas.
    5. Preenche a constante SHAREPOINT do index.html com o endereço do site e o ID do grupo.
  Pode ser rodado mais de uma vez: o que já existe é reaproveitado. Use -WhatIf para só mostrar o que faria.

  Requisitos (nenhum módulo para instalar):
    - Azure CLI logado na TOVERI:  az login --tenant 874641cf-fce4-4923-b71f-a1d725541626
      (usado só para o grupo, pelo Microsoft Graph).
    - O aplicativo "Portal TOVERI - Configuração" aprovado por um administrador (permissão delegada
      AllSites.FullControl do SharePoint). O script pede o login dele por código, no navegador.
    - Quem roda precisa poder criar sites no SharePoint (padrão na TOVERI) e grupos de segurança.

.EXAMPLE
  .\configurar-avisos.ps1 -WhatIf
.EXAMPLE
  .\configurar-avisos.ps1 -Publicadores mariana@toveri.com.br -LeitoresCiencias mariana@toveri.com.br
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    # Quem pode publicar avisos (além de quem roda o script, que entra sempre).
    [string[]] $Publicadores = @(),
    # Quem do RH vê as ciências de todo mundo (Controle total na lista CienciasPortal).
    [string[]] $LeitoresCiencias = @(),
    [string] $SiteUrl = 'https://toveri77.sharepoint.com/sites/PortalTOVERI',
    [string] $SiteTitulo = 'Portal TOVERI',
    [string] $NomeGrupo = 'Portal - Publicadores',
    # Locatário e aplicativo da TOVERI. Não altere.
    [string] $TenantId = '874641cf-fce4-4923-b71f-a1d725541626',
    [string] $ClientId = 'd2663390-247c-48ad-b47d-c2a2c0be0dfb'
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$SiteUrl = $SiteUrl.TrimEnd('/')
$spRaiz = 'https://' + ([uri]$SiteUrl).Host
$simula = [bool]$WhatIfPreference

function Etapa($texto) { Write-Host "`n== $texto" -ForegroundColor Cyan }
function Ok($texto) { Write-Host "   $texto" -ForegroundColor Green }
function Aviso($texto) { Write-Host "   $texto" -ForegroundColor Yellow }
function Faria($texto) { Write-Host "   [simulação] $texto" -ForegroundColor Magenta }
# Executa a mudança, ou só descreve quando for -WhatIf.
function Fazer([string] $descricao, [scriptblock] $acao) {
    if ($simula) { Faria $descricao; return $null }
    $r = & $acao
    Ok $descricao
    return $r
}
function CodigoHttp($erro) {
    try { return [int]$erro.Exception.Response.StatusCode } catch { return 0 }
}

# ---------------------------------------------------------------- Graph (pelo Azure CLI): conta e grupo
Etapa 'Conferindo o login do Azure CLI'
$az = Join-Path $env:LOCALAPPDATA 'Programs\AzureCLI\bin\az.cmd'
if (-not (Test-Path $az)) { $az = 'az' }
$conta = & $az account show --query '{u:user.name,t:tenantId}' -o json 2>$null | ConvertFrom-Json
if (-not $conta) { throw "Faça login no Azure CLI: az login --tenant $TenantId" }
if ($conta.t -ne $TenantId) { throw "O Azure CLI está no locatário $($conta.t), e não no da TOVERI. Rode: az login --tenant $TenantId" }
$graphToken = & $az account get-access-token --resource-type ms-graph --tenant $TenantId --query accessToken -o tsv
$gh = @{ Authorization = "Bearer $graphToken" }
function Graph($metodo, $caminho, $corpo) {
    $p = @{ Method = $metodo; Uri = "https://graph.microsoft.com/v1.0$caminho"; Headers = $gh }
    if ($null -ne $corpo) {
        $p.Body = [Text.Encoding]::UTF8.GetBytes(($corpo | ConvertTo-Json -Depth 10 -Compress))
        $p.ContentType = 'application/json'
    }
    Invoke-RestMethod @p
}
$eu = Graph GET '/me?$select=id,userPrincipalName,mail'
$euEmail = if ($eu.mail) { $eu.mail } else { $eu.userPrincipalName }
Ok "Conectado como $($eu.userPrincipalName) no locatário da TOVERI"

Etapa "1. Grupo '$NomeGrupo'"
$filtro = [uri]::EscapeDataString("displayName eq '$($NomeGrupo.Replace("'", "''"))'")
$grupo = (Graph GET "/groups?`$filter=$filtro&`$select=id,displayName").value | Select-Object -First 1
if ($grupo) {
    Ok "Já existe (ID $($grupo.id))"
} else {
    $grupo = Fazer "Grupo de segurança '$NomeGrupo' criado" {
        Graph POST '/groups' @{
            displayName     = $NomeGrupo
            description     = 'Quem pode publicar avisos no Portal TOVERI'
            mailEnabled     = $false
            mailNickname    = 'portal-publicadores'
            securityEnabled = $true
            'owners@odata.bind'  = @("https://graph.microsoft.com/v1.0/users/$($eu.id)")
        }
    }
}
$grupoId = if ($grupo) { $grupo.id } else { '<ID do grupo novo>' }
$membrosAtuais = @()
if ($grupo) { $membrosAtuais = @((Graph GET "/groups/$($grupo.id)/members?`$select=id&`$top=999").value | ForEach-Object { $_.id }) }
foreach ($pessoa in (@($euEmail) + $Publicadores | Select-Object -Unique)) {
    $u = Graph GET "/users/$([uri]::EscapeDataString($pessoa))?`$select=id,displayName"
    if ($membrosAtuais -contains $u.id) { Ok "$($u.displayName) já está no grupo"; continue }
    Fazer "$($u.displayName) incluído no grupo" {
        Graph POST "/groups/$($grupo.id)/members/`$ref" @{ '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$($u.id)" } | Out-Null
    } | Out-Null
}

# ---------------------------------------------------------------- SharePoint (pelo aplicativo de configuração)
Etapa 'Login no SharePoint pelo aplicativo "Portal TOVERI - Configuração"'
$dc = Invoke-RestMethod -Method POST -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/devicecode" `
    -Body @{ client_id = $ClientId; scope = "$spRaiz/AllSites.FullControl offline_access" }
Write-Host "   $($dc.message)" -ForegroundColor White
try { Set-Clipboard -Value $dc.user_code -WhatIf:$false; Aviso "(o código $($dc.user_code) já está copiado)" } catch {}
try { Start-Process $dc.verification_uri -WhatIf:$false } catch {}
$spToken = $null
$limite = (Get-Date).AddSeconds([int]$dc.expires_in)
while (-not $spToken -and (Get-Date) -lt $limite) {
    Start-Sleep -Seconds ([int]$dc.interval)
    try {
        $t = Invoke-RestMethod -Method POST -Uri "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token" -Body @{
            grant_type = 'urn:ietf:params:oauth:grant-type:device_code'; client_id = $ClientId; device_code = $dc.device_code }
        $spToken = $t.access_token
    } catch {
        $e = $null; try { $e = $_.ErrorDetails.Message | ConvertFrom-Json } catch {}
        if ($e -and $e.error -in @('authorization_pending', 'slow_down')) { continue }
        if ($e -and $e.error_description -match 'AADSTS65001|AADSTS90094|consent') {
            throw 'O aplicativo "Portal TOVERI - Configuração" ainda não foi aprovado por um administrador. Peça ao TI para aprovar e rode de novo.'
        }
        if ($e) { throw "Login recusado: $($e.error_description)" }
        throw
    }
}
if (-not $spToken) { throw 'O código de login expirou. Rode o script de novo.' }
Ok 'Login feito'

function Sp($metodo, $caminho, $corpo, $extras = @{}) {
    $h = @{ Authorization = "Bearer $spToken"; Accept = 'application/json;odata=nometadata' }
    foreach ($k in $extras.Keys) { $h[$k] = $extras[$k] }
    $uri = if ($caminho -match '^https://') { $caminho } else { "$SiteUrl$caminho" }
    $p = @{ Method = $metodo; Uri = $uri; Headers = $h }
    if ($null -ne $corpo) {
        $p.Body = [Text.Encoding]::UTF8.GetBytes(($corpo | ConvertTo-Json -Depth 10 -Compress))
        $p.ContentType = 'application/json;odata=nometadata'
    }
    Invoke-RestMethod @p
}
function Existe($caminho) {
    try { Sp GET $caminho | Out-Null; return $true }
    catch { if ((CodigoHttp $_) -eq 404) { return $false } throw }
}

Etapa "2. Site '$SiteTitulo' ($SiteUrl)"
$st = Sp GET "$spRaiz/_api/SPSiteManager/status?url='$([uri]::EscapeDataString($SiteUrl))'"
if ($st.SiteStatus -eq 2) {
    Ok 'Já existe'
} elseif ($simula) {
    Faria "Site de comunicação '$SiteTitulo' criado em branco, em português, com $euEmail como dono"
    Faria 'Listas AvisosPortal e CienciasPortal criadas com as colunas, o índice e as permissões'
    Faria "index.html preenchido com o site e o ID do grupo"
    Etapa 'Fim da simulação: nada foi alterado no SharePoint'
    return
} else {
    if ($st.SiteStatus -ne 1) {
        Sp POST "$spRaiz/_api/SPSiteManager/create" @{ request = @{
            Title = $SiteTitulo; Url = $SiteUrl; Lcid = 1046; ShareByEmailEnabled = $false
            Description = 'Avisos e ciências do Portal TOVERI'; WebTemplate = 'SITEPAGEPUBLISHING#0'
            SiteDesignId = 'f6cc5403-0d63-442e-96c0-285923709ffc'; Owner = $euEmail } } | Out-Null
        Ok 'Pedido de criação enviado; aguardando o SharePoint preparar o site'
    }
    for ($i = 0; $i -lt 40 -and $st.SiteStatus -ne 2; $i++) {
        Start-Sleep -Seconds 15
        $st = Sp GET "$spRaiz/_api/SPSiteManager/status?url='$([uri]::EscapeDataString($SiteUrl))'"
        if ($st.SiteStatus -eq 3) { throw 'O SharePoint informou erro ao criar o site.' }
    }
    if ($st.SiteStatus -ne 2) { throw 'O site ainda não ficou pronto. Rode o script de novo daqui a alguns minutos.' }
    Ok 'Site criado'
}

# ---------------------------------------------------------------- listas e colunas
function CampoXml($nome, $tipo, [switch] $Indexado) {
    $ind = if ($Indexado) { ' Indexed="TRUE"' } else { '' }
    $base = "Name=`"$nome`" StaticName=`"$nome`" DisplayName=`"$nome`"$ind"
    switch ($tipo) {
        'Texto'     { "<Field Type=`"Text`" $base MaxLength=`"255`" />" }
        'TextoLongo'{ "<Field Type=`"Note`" $base RichText=`"FALSE`" NumLines=`"6`" />" }
        'SimNao'    { "<Field Type=`"Boolean`" $base><Default>0</Default></Field>" }
        'DataHora'  { "<Field Type=`"DateTime`" $base Format=`"DateTime`" />" }
    }
}
function GarantirLista($titulo, $descricao, $campos) {
    $l = "/_api/web/lists/getbytitle('$titulo')"
    if (Existe $l) { Ok "Lista $titulo já existe" }
    elseif ($simula) { Faria "Lista $titulo criada, com as colunas $(($campos | ForEach-Object { $_.n }) -join ', ')"; return }
    else { Fazer "Lista $titulo criada" { Sp POST '/_api/web/lists' @{ Title = $titulo; BaseTemplate = 100; Description = $descricao } | Out-Null } | Out-Null }
    foreach ($c in $campos) {
        $tem = (Sp GET "$l/fields?`$filter=InternalName eq '$($c.n)'&`$select=InternalName,Indexed").value | Select-Object -First 1
        if (-not $tem) {
            Fazer "  coluna $($c.n) criada" {
                # 28 = incluir em todos os tipos de conteúdo + usar o nome como nome interno + mostrar no modo padrão
                Sp POST "$l/fields/createfieldasxml" @{ parameters = @{ SchemaXml = $c.x; Options = 28 } } | Out-Null
            } | Out-Null
        } elseif ($c.i -and -not $tem.Indexed) {
            Fazer "  índice na coluna $($c.n)" {
                Sp POST "$l/fields/getbyinternalnameortitle('$($c.n)')" @{ Indexed = $true } @{ 'X-HTTP-Method' = 'MERGE'; 'IF-MATCH' = '*' } | Out-Null
            } | Out-Null
        } else { Ok "  coluna $($c.n) já existe" }
    }
}
function C($n, $tipo, [switch] $Indexado) { @{ n = $n; i = [bool]$Indexado; x = (CampoXml $n $tipo -Indexado:$Indexado) } }

Etapa '3. Lista AvisosPortal'
GarantirLista 'AvisosPortal' 'Avisos do Portal TOVERI (publicados pelo próprio portal)' @(
    (C 'Texto' 'TextoLongo'), (C 'Categoria' 'Texto'), (C 'Tipo' 'Texto'), (C 'Fixado' 'SimNao'),
    (C 'PublicarEm' 'DataHora'), (C 'ExpiraEm' 'DataHora'), (C 'Aniversariante' 'Texto'), (C 'Setor' 'Texto'),
    (C 'RepetirAnual' 'SimNao'), (C 'Notificado' 'SimNao'))

Etapa '4. Lista CienciasPortal'
GarantirLista 'CienciasPortal' 'Quem deu ciência de cada aviso do Portal TOVERI' @(
    (C 'AvisoId' 'Texto'), (C 'Email' 'Texto' -Indexado), (C 'Nome' 'Texto'))

if ($simula) {
    Faria 'CienciasPortal: cada pessoa vê e edita só as próprias ciências'
    Faria "AvisosPortal: Todos, exceto usuários externos = Leitura; $NomeGrupo = Editar"
    Faria "CienciasPortal: Todos, exceto usuários externos = Colaborar$(if ($LeitoresCiencias) { '; ' + ($LeitoresCiencias -join ', ') + ' = Controle total' })"
    Faria "index.html preenchido com o site e o ID do grupo"
    Etapa 'Fim da simulação: nada foi alterado'
    return
}

# Cada pessoa só vê e edita as próprias ciências (2 = só os itens criados pelo usuário)
$lc ="/_api/web/lists/getbytitle('CienciasPortal')"
Sp POST $lc @{ ReadSecurity = 2; WriteSecurity = 2 } @{ 'X-HTTP-Method' = 'MERGE'; 'IF-MATCH' = '*' } | Out-Null
$seg = $null; try { $seg = Sp GET "$lc`?`$select=ReadSecurity,WriteSecurity" } catch {}
if (-not $seg -or $seg.ReadSecurity -ne 2 -or $seg.WriteSecurity -ne 2) {
    # Reserva: mesma mudança pela API do cliente (CSOM), caso a REST não aceite essas propriedades
    $xml = @"
<Request AddExpandoFieldTypeSuffix="true" SchemaVersion="15.0.0.0" LibraryVersion="16.0.0.0" ApplicationName="Portal TOVERI" xmlns="http://schemas.microsoft.com/sharepoint/clientquery/2009"><Actions><SetProperty Id="10" ObjectPathId="5" Name="ReadSecurity"><Parameter Type="Int32">2</Parameter></SetProperty><SetProperty Id="11" ObjectPathId="5" Name="WriteSecurity"><Parameter Type="Int32">2</Parameter></SetProperty><Method Name="Update" Id="12" ObjectPathId="5" /></Actions><ObjectPaths><StaticProperty Id="1" TypeId="{3747adcd-a3c3-41b9-bfab-4a64dd2f1e0a}" Name="Current" /><Property Id="2" ParentId="1" Name="Web" /><Property Id="3" ParentId="2" Name="Lists" /><Method Id="5" ParentId="3" Name="GetByTitle"><Parameters><Parameter Type="String">CienciasPortal</Parameter></Parameters></Method></ObjectPaths></Request>
"@
    $r = Invoke-RestMethod -Method POST -Uri "$SiteUrl/_vti_bin/client.svc/ProcessQuery" -ContentType 'text/xml' `
        -Headers @{ Authorization = "Bearer $spToken" } -Body ([Text.Encoding]::UTF8.GetBytes($xml))
    if ($r[0].ErrorInfo) { throw "Não consegui ativar as permissões de nível de item: $($r[0].ErrorInfo.ErrorMessage)" }
}
Ok 'Cada pessoa vê e edita só as próprias ciências'

# ---------------------------------------------------------------- permissões
Etapa '5. Permissões das listas'
$papel = @{}
foreach ($tipo in 2, 3, 5, 6) { $papel[$tipo] = (Sp GET "/_api/web/roledefinitions/getbytype($tipo)?`$select=Id").Id }  # 2 Leitura, 3 Colaborar, 5 Controle total, 6 Editar
function Principal($logon) { (Sp POST '/_api/web/ensureuser' @{ logonName = $logon }).Id }
$todos = Principal "c:0-.f|rolemanager|spo-grid-all-users/$TenantId"   # Todos, exceto usuários externos
$pub = Principal "c:0t.c|tenant|$grupoId"
$grupoMembros = (Sp GET '/_api/web/associatedmembergroup?$select=Id').Id
$grupoVisitantes = (Sp GET '/_api/web/associatedvisitorgroup?$select=Id').Id

function Permissoes($titulo, $concessoes) {
    $l = "/_api/web/lists/getbytitle('$titulo')"
    if (-not (Sp GET "$l`?`$select=HasUniqueRoleAssignments").HasUniqueRoleAssignments) {
        Sp POST "$l/breakroleinheritance(copyRoleAssignments=true,clearSubscopes=true)" | Out-Null
        Ok "$titulo deixou de herdar as permissões do site"
    }
    # Os grupos Membros e Visitantes do site não entram nas listas: o acesso vem só do que está abaixo
    foreach ($g in $grupoMembros, $grupoVisitantes) {
        try { Sp POST "$l/roleassignments/getbyprincipalid($g)/deleteobject()" | Out-Null } catch { if ((CodigoHttp $_) -ne 404) { throw } }
    }
    foreach ($c in $concessoes) {
        Sp POST "$l/roleassignments/addroleassignment(principalid=$($c.p),roledefid=$($papel[$c.t]))" | Out-Null
        Ok "$titulo`: $($c.d)"
    }
}
Permissoes 'AvisosPortal' @(
    @{ p = $todos; t = 2; d = 'Todos, exceto usuários externos: Leitura' },
    @{ p = $pub; t = 6; d = "$NomeGrupo`: Editar" })
$ciencias = @(@{ p = $todos; t = 3; d = 'Todos, exceto usuários externos: Colaborar' })
foreach ($pessoa in $LeitoresCiencias) {
    $ciencias += @{ p = (Principal "i:0#.f|membership|$pessoa"); t = 5; d = "$pessoa`: Controle total (vê as ciências de todos)" }
}
Permissoes 'CienciasPortal' $ciencias

# ---------------------------------------------------------------- index.html
Etapa '6. Configuração do portal (index.html)'
$siteGraph = ([uri]$SiteUrl).Host + ':' + ([uri]$SiteUrl).AbsolutePath
$index = Join-Path $PSScriptRoot '..\index.html'
if (Test-Path $index) {
    $txt = [IO.File]::ReadAllText($index, [Text.Encoding]::UTF8)
    $novo = [regex]::Replace($txt, '(const SHAREPOINT=\{\s*site:)"[^"]*"', "`$1`"$siteGraph`"")
    $novo = [regex]::Replace($novo, '(\s+publicadores:)"[^"]*"', "`$1`"$grupoId`"")
    [IO.File]::WriteAllText((Resolve-Path $index), $novo, (New-Object Text.UTF8Encoding($false)))
    Ok "SHAREPOINT.site = $siteGraph"
    Ok "SHAREPOINT.publicadores = $grupoId"
} else { Aviso "index.html não encontrado; preencha à mão: site = $siteGraph, publicadores = $grupoId" }

Etapa 'Pronto (nada aqui é senha)'
[ordered]@{ Site = $SiteUrl; SiteParaOPortal = $siteGraph; GrupoPublicadores = $grupoId } | ConvertTo-Json
