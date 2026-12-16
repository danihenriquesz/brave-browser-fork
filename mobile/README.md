# Perfis do Brave para Android e iOS

Em **Definições → Perfis**, cria um perfil, dá-lhe um nome e seleciona-o. A app indica qual está ativo. A mudança aplica-se a todas as janelas no próximo arranque.

| Sistema | Mudar de perfil | Gerir perfis |
| --- | --- | --- |
| Android | Toca no perfil e escolhe **Mudar e reiniciar**. | Toca no nome para abrir as opções. |
| iOS e iPadOS | Seleciona o perfil, fecha o Brave por completo no seletor de aplicações e abre-o de novo. | Usa o botão de reticências. **Manter o perfil ativo** cancela a mudança pendente. |

O perfil original mantém os caminhos de dados da instalação. Podes mudar o nome de qualquer perfil. Só podes apagar um perfil adicional se estiver inativo e sem mudança pendente. A confirmação de eliminação abrange os dados locais que ainda não tenham sido sincronizados.

Os perfis organizam os dados de navegação. Qualquer pessoa com acesso à aplicação desbloqueada pode escolher outro perfil. Transferências, serviços do sistema, extensões, widgets e algumas caches podem ser partilhados. Usar a mesma cadeia de sincronização pode trazer dados de um perfil para outro.

## Implementação

Esta fork aplica as alterações ao [Brave Core 1.103.44](https://github.com/brave/brave-core/tree/03c4b056fda42cc0dec548f96dc54c5a807ae554). O programa [prepare.py](prepare.py) verifica a revisão, aplica as alterações aos ficheiros existentes e instala os novos ficheiros antes da inicialização do Chromium. Os nomes de apresentação nunca são usados como caminhos.

- No iOS, o gestor de perfis do Chromium recebe o identificador do perfil no arranque. O WebKit usa o mesmo UUID para os novos perfis. Cada um tem a sua base de dados de separadores, preferências de navegação e motores de pesquisa. O bloqueio do browser e a VPN continuam associados à instalação.
- No Android, o processo principal escolhe o diretório de dados, a cache e as preferências antes de inicializar o Chromium. O catálogo de perfis fica fora desses diretórios. As alterações da seleção são gravadas antes de reiniciar o processo.
- A navegação privada continua disponível no perfil ativo.

## Compilação

Usa diretórios de trabalho novos para cada plataforma. A compilação completa obtém o código do Chromium e pode demorar várias horas. Os comandos partem da raiz desta fork.

### iOS

Segue os [pré-requisitos do Brave para iOS](https://github.com/brave/brave-browser/wiki/iOS-Development-Environment). A [compilação da release](../.github/workflows/ios-profiles.yml) utiliza um Mac do GitHub com Xcode 27.2, Node 26.13.1 e pnpm 11.28.11.

```bash
mobile/build-ios.sh "$HOME/build-brave-ios"
```

A compilação independente usa valores de teste para as chaves dos serviços do Brave. A sincronização, a tradução, o Leo e outras funcionalidades que dependam dessas chaves podem não funcionar. Para usar credenciais próprias, define `BRAVE_IOS_BUILD_ENV_FILE` com o caminho de um ficheiro de configuração `.env` antes de executar o comando. O script ajusta os metadados de ligação dos frameworks iOS e verifica as saídas geradas antes de iniciar a compilação.

O resultado esperado é `Brave-Profiles.ipa` para dispositivos arm64. O identificador `io.github.danihenriquesz.brave.browser` distingue esta app do Brave oficial, cujos dados locais ficam separados. O IPA é preparado sem assinatura. É preciso assiná-lo para instalar num dispositivo. Funcionalidades que exigem permissões específicas da Apple podem depender da assinatura utilizada.

Em **Actions → Build Brave Profiles for iOS**, uma execução manual a partir de `master` tenta compilar e publicar a versão definida em [release-version](release-version). A alteração dessa versão em `master` também inicia o processo. A publicação exige um arquivo de dispositivo válido com o código dos perfis e os recursos de português e inglês. O único ficheiro anexado pela automatização é o IPA. O GitHub disponibiliza automaticamente ligações para o código-fonte.

### Android

Com os [pré-requisitos do Brave para Android](https://github.com/brave/brave-browser/wiki/Android-Development-Environment) instalados em Linux, prepara uma cópia separada.

```bash
python3 mobile/prepare.py android "$HOME/build-brave-android/src/brave"
cd "$HOME/build-brave-android/src/brave"
pnpm run init --target_os=android --target_arch=arm64 --no-history
pnpm run build Release --target_os=android --target_arch=arm64
```

## Verificação

Os [testes automáticos](../.github/workflows/mobile-checks.yml) cobrem o catálogo, cinco arranques do modelo Swift em processos separados, a aplicação dos patches, a sintaxe Swift e as verificações do arquivo. O funcionamento das interfaces e a separação de dados no browser completo exigem testes em dispositivo.

1. No perfil original, guarda um marcador, mantém um separador aberto e inicia uma sessão num site de teste.
2. Cria outro perfil e muda para ele. Confirma que não aparecem o marcador, o separador, o histórico nem a sessão anterior.
3. No segundo perfil, abre outro separador, guarda um marcador e muda o nome. Reinicia e confirma que os dados continuam disponíveis.
4. Limpa os dados de sites do segundo perfil. Volta ao original e confirma que a sessão e o marcador iniciais continuam disponíveis.
5. Verifica o bloqueio do browser em ambos os perfis e repete a mudança com várias janelas. Confirma que só é possível apagar perfis adicionais inativos, com confirmação explícita.
