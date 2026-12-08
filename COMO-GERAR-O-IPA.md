# Gerar o .ipa em 5 minutos (sem Mac)

1. Crie um repositório **público** no GitHub chamado `vitalis-bridge` (github.com/new).
2. Na página do repositório: **Add file → Upload files** → arraste **todo o conteúdo** desta pasta
   (incluindo a pasta oculta `.github`) → **Commit changes**.
3. Abra a aba **Actions** → clique em **build-ipa** → **Run workflow** → **Run workflow**.
4. Espere ~10 minutos. No fim, abra a execução e baixe o artefato **VitalisBridge-ipa**
   (é um .zip com o `VitalisBridge.ipa` dentro).
5. No iPhone: baixe o artefato, descompacte no app Arquivos e instale o `.ipa` com **Sideloadly**
   (pelo PC) ou **AltStore / SideStore** (direto no iPhone).

> O .ipa sai **sem assinatura** — o Sideloadly/AltStore assina com o seu Apple ID na instalação.
