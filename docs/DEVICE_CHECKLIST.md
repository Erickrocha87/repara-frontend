# Checklist de verificação manual em aparelho

Escopo: protótipo do fluxo completo (spec `docs/specs/2026-11-16-prototipo-fluxo-completo.md`, T18, R-4). Câmera, GPS, galeria e permissões nativas só se verificam em aparelho real: os testes automatizados usam fakes.

Convenção: cada item começa como `NÃO EXECUTADO (precisa de aparelho)`. Ao executar, troque por `OK` ou `FALHOU` e anote aparelho, SO e versão do build ao lado. Nada aqui foi verificado ainda.

Registro da rodada (preencher):

- Aparelho Android: ______ (modelo, versão do Android, tem flash? sim/não)
- Aparelho iPhone: ______ (modelo, versão do iOS)
- Build testado (commit/arquivo): ______
- Data e responsável: ______

## 1. Build e pacote

### Android

- [ ] NÃO EXECUTADO (precisa de aparelho) Release do protótipo: `flutter build apk --release --dart-define=MOCK_MODE=true` termina sem erro e instala.
- [ ] NÃO EXECUTADO (precisa de aparelho) Sem `MOCK_MODE=true` o app de release mostra a tela de configuração (não o app com dados mock).
- [ ] NÃO EXECUTADO (precisa de aparelho) Permissões do APK de release (`aapt2 dump permissions app-release.apk`): somente `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_NETWORK_STATE` e a permissão de assinatura do androidx. Sem `INTERNET`, `ACCESS_BACKGROUND_LOCATION`, `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`.
- [ ] NÃO EXECUTADO (precisa de aparelho) Em Configurações > Apps > Repara > Permissões aparecem só Câmera e Localização (sem Microfone, sem Arquivos e mídia).

### iOS

- [ ] NÃO EXECUTADO (precisa de aparelho) Build de release: `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa` (e `--dart-define=MOCK_MODE=true` para o protótipo) termina sem erro.
- [ ] NÃO EXECUTADO (precisa de aparelho) Upload ao TestFlight sem o aviso ITMS-90683 (chave de uso ausente no `Info.plist`).
- [ ] NÃO EXECUTADO (precisa de aparelho) Em Ajustes > Repara aparecem só Câmera, Fotos (se pedido) e Localização; sem Microfone.
- [ ] NÃO EXECUTADO (precisa de aparelho) Registrar por que `NSMicrophoneUsageDescription` existe em `ios/Runner/Info.plist`: o README do `camera` (versão 0.12.2) exige a chave mesmo com `enableAudio: false`, e a T9 garante esse valor em `camera_gateway.dart`. O diálogo de microfone nunca aparece com áudio desligado (ADR-002). Confirmar no build de release que nenhum diálogo de microfone surge e anotar a evidência.

### Testes de integração

- [ ] NÃO EXECUTADO (precisa de aparelho) Rodar `flutter test integration_test/report_flow_test.dart -d <aparelho/emulador/windows com Modo Desenvolvedor>` e registrar o resultado. No `integration_test` o AC-24 (360x640, textScale 1.3) depende de `useTestScreen` funcionar no binding ao vivo; se não funcionar, só o espelho `test/integration_like/report_flow_test.dart` garante o AC-24.

### Pendências de release (não bloqueiam o protótipo, bloqueiam a publicação)

- [ ] NÃO EXECUTADO (precisa de aparelho) `applicationId` ainda é `com.example.repara`: trocar pelo id definitivo antes de qualquer publicação.
- [ ] NÃO EXECUTADO (precisa de aparelho) `android:allowBackup` do manifest: decidir (a foto e o rascunho vivem só em memória, mas confirmar que nada sensível entra no backup do Android).
- [ ] NÃO EXECUTADO (precisa de aparelho) Assinatura de release e perfis de provisionamento iOS definitivos.

## 2. Permissões (câmera e localização)

Repetir em Android e em iPhone, sempre com o app recém-instalado ou com as permissões revertidas nas configurações.

- [ ] NÃO EXECUTADO (precisa de aparelho) Ao abrir o app e o mapa, nenhum pedido de permissão aparece (AC-7).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Registrar" abre a captura com o texto explicativo e o botão "Continuar", sem diálogo do sistema ainda.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Continuar" dispara o pedido de câmera e o de localização, com o texto pt-BR do `Info.plist` no iOS.
- [ ] NÃO EXECUTADO (precisa de aparelho) Conceder as duas: preview aparece e a pill vai de "Obtendo localização…" a "Local capturado · precisão ±N m".
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar a câmera (uma vez): mensagem "Sem permissão para usar a câmera…", "Tentar novamente" pede de novo, a galeria continua disponível.
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar a câmera "para sempre" (Android: segunda negação / "Não perguntar novamente"; iOS: negar no diálogo): aparece "Abrir configurações" e o botão abre as configurações do app. Anotar se o Android distingue "permanente" (limitação conhecida da T9: no Android a negação permanente da câmera pode aparecer como negação simples).
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar a localização (uma vez): pill com "Tentar de novo"; o obturador e a galeria ficam sem efeito, com a mensagem certa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar a localização "para sempre": pill com "Abrir configurações" e "Tentar de novo".
- [ ] NÃO EXECUTADO (precisa de aparelho) "Abrir configurações" leva às configurações do app; ao conceder e voltar, "Tentar de novo" (ou voltar à tela) retoma o preview/GPS sem travar.
- [ ] NÃO EXECUTADO (precisa de aparelho) GPS desligado no aparelho: pill "A localização do aparelho está desligada…" com "Abrir configurações"; ligar o GPS e tocar "Tentar de novo" libera o obturador.
- [ ] NÃO EXECUTADO (precisa de aparelho) R-12: sem localização o usuário não consegue registrar (obturador e galeria sem efeito). Confirmar o comportamento e registrar a decisão de produto pendente (permitir escolher o local manualmente).
- [ ] NÃO EXECUTADO (precisa de aparelho) iOS: o diálogo de localização oferece só "Durante o uso" (sem "Sempre"); nenhum diálogo de microfone aparece em nenhum momento.
- [ ] NÃO EXECUTADO (precisa de aparelho) Android 12+: o diálogo de localização oferece "Precisa" e "Aproximada"; testar escolher só "Aproximada" e conferir a precisão exibida (±N m maior) e que o fluxo continua.

## 3. Câmera

- [ ] NÃO EXECUTADO (precisa de aparelho) Preview nítido, na orientação certa, com os cantos de enquadramento e "Enquadre o problema dentro das marcas". Anotar faixas pretas (o preview real pode não preencher a área).
- [ ] NÃO EXECUTADO (precisa de aparelho) Obturador tira uma única foto mesmo com dois toques rápidos (AC-9) e navega uma vez para Detalhes (um só item novo na pilha: o "voltar" volta à captura, não a uma segunda Detalhes).
- [ ] NÃO EXECUTADO (precisa de aparelho) Obturador desabilitado enquanto a pill está em "Obtendo localização…" e habilita ao fixar o GPS.
- [ ] NÃO EXECUTADO (precisa de aparelho) Flash: o botão alterna os 3 modos (desligado, automático, ligado) com o rótulo/tooltip correto ("Flash desligado/automático/ligado") e o modo escolhido é aplicado na foto (testar em ambiente escuro com "ligado").
- [ ] NÃO EXECUTADO (precisa de aparelho) AC-10, limitação: o `camera` 0.12.2 não informa se o aparelho tem flash, então os 3 modos aparecem sempre. Em aparelho sem flash (ou câmera frontal) anotar o que acontece ao tocar; se o botão aparecer sem efeito, abrir pendência (esconder o controle).
- [ ] NÃO EXECUTADO (precisa de aparelho) iOS: a câmera inicia com o flash desligado (não em "automático") depois de abrir.
- [ ] NÃO EXECUTADO (precisa de aparelho) Mandar o app para background na captura (home/recentes) e voltar: o preview reinicializa sem tela preta e sem travar (AC-11).
- [ ] NÃO EXECUTADO (precisa de aparelho) Ir a Detalhes e voltar pela seta: a câmera reabre.
- [ ] NÃO EXECUTADO (precisa de aparelho) LED/indicador de câmera em uso (ponto verde no iOS 14+, ícone de privacidade no Android 12+) apaga ao sair da captura (Cancelar, Detalhes, background) e ao concluir o fluxo.
- [ ] NÃO EXECUTADO (precisa de aparelho) Sem foto do usuário tirada, a câmera nunca abre antes de "Continuar" (conferir o indicador de câmera ao abrir só o mapa).
- [ ] NÃO EXECUTADO (precisa de aparelho) Ligação telefônica ou outro app usando a câmera durante a captura: a tela mostra "A câmera não está disponível agora…" com "Tentar novamente", sem travar.

## 4. GPS

- [ ] NÃO EXECUTADO (precisa de aparelho) A pill passa por "Obtendo localização…" e chega a "Local capturado · precisão ±N m", com N coerente com o aparelho (a céu aberto, poucos metros).
- [ ] NÃO EXECUTADO (precisa de aparelho) Tempo até a primeira leitura: anotar (ao ar livre e em ambiente fechado). Em ambiente fechado, conferir o comportamento do timeout ("Não foi possível obter sua localização." e a leitura que chega depois volta a "Local capturado").
- [ ] NÃO EXECUTADO (precisa de aparelho) A coordenada exibida em Detalhes bate com a posição real (formato de coordenadas e "GPS do aparelho · precisão ±N m").
- [ ] NÃO EXECUTADO (precisa de aparelho) Só localização em uso: sem notificação de serviço em primeiro plano, sem ícone de localização depois de sair da captura (Android: indicador de localização some; iOS: seta de localização some).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Refazer foto" relê a localização (a pill volta a "Obtendo localização…" e fixa a nova posição, AC-15); testar andando alguns metros entre as fotos.

## 5. Galeria

- [ ] NÃO EXECUTADO (precisa de aparelho) Android 13+: o seletor aberto é o photo picker do sistema e o app NÃO pede permissão de armazenamento/mídia.
- [ ] NÃO EXECUTADO (precisa de aparelho) Android 12 ou anterior: o seletor abre e funciona sem pedir permissão de armazenamento.
- [ ] NÃO EXECUTADO (precisa de aparelho) iOS: o seletor de fotos abre (PHPicker) e a foto escolhida vai para Detalhes; anotar se o sistema pediu acesso a Fotos.
- [ ] NÃO EXECUTADO (precisa de aparelho) Escolher uma foto grande (12 MP ou mais): Detalhes mostra a prévia sem travar nem estourar memória.
- [ ] NÃO EXECUTADO (precisa de aparelho) Cancelar o seletor: nada muda, a captura continua e a câmera segue ativa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Galeria sem localização pronta: o seletor não abre e a mensagem explica o que falta (ADR-003: a foto da galeria recebe a posição atual do aparelho, e Detalhes avisa isso).

## 6. Arquivos temporários e privacidade

- [ ] NÃO EXECUTADO (precisa de aparelho) Depois de tirar a foto, de escolher na galeria, de descartar e de concluir o fluxo, o arquivo temporário da foto não permanece (Android: `adb shell run-as <applicationId> ls cache` em build de debug, ou inspeção do cache; iOS: container do app pelo Xcode). Anotar o que sobra (resíduo de cache do `image_picker` é limitação conhecida).
- [ ] NÃO EXECUTADO (precisa de aparelho) Ao fechar e reabrir o app, nenhuma foto, coordenada, descrição ou código anterior reaparece (nada persistido).
- [ ] NÃO EXECUTADO (precisa de aparelho) `adb logcat` / console do Xcode durante o fluxo completo: nenhuma coordenada, bytes de foto, caminho de arquivo ou código de protocolo aparece nos logs.
- [ ] NÃO EXECUTADO (precisa de aparelho) A tela de recentes do sistema com o app na captura/Detalhes: anotar se mostra foto (limitação conhecida: sem `FLAG_SECURE`, ADR-004).

## 7. Detalhes e "Ajustar pino"

- [ ] NÃO EXECUTADO (precisa de aparelho) Detalhes: "Continuar" fica desabilitado e explica o motivo até haver descrição; o teclado não cobre o campo nem o botão (rolagem funciona com teclado aberto).
- [ ] NÃO EXECUTADO (precisa de aparelho) A categoria sugerida mostra "confiança 87%" com o selo "Demonstração"; "Alterar" lista as categorias e a escolha vale.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Ajustar pino": o pino arrasta com o dedo, o círculo de 100 m limita o deslocamento e o valor "deslocado N metros" acompanha.
- [ ] NÃO EXECUTADO (precisa de aparelho) Botões de passo (norte/sul/leste/oeste, 10 m) funcionam e respeitam o limite de 100 m.
- [ ] NÃO EXECUTADO (precisa de aparelho) Confirmar atualiza o local do rascunho e a origem passa a "ajustada manualmente"; Cancelar não altera nada.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Refazer foto" volta à captura preservando categoria e descrição (e relendo o GPS).

## 8. Duplicidade, Protocolo e Acompanhamento

- [ ] NÃO EXECUTADO (precisa de aparelho) Duplicidade: as duas semelhantes aparecem, ordenadas, com "Mais próximo", relatos, "há N dias", semelhança alta/média e o selo "Demonstração" em cada card.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Nenhum destes — registrar novo" registra e abre o Protocolo; "É o mesmo problema" também, com a frase de "somado".
- [ ] NÃO EXECUTADO (precisa de aparelho) Protocolo: código `REP-DEMO-…`, aviso "Guarde-o" e sem seta de voltar; o botão/gesto de voltar do sistema leva ao mapa (não de volta à duplicidade).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Copiar código" grava no clipboard (colar em outro app) e o rótulo troca para "Código copiado" por ~2 s. Android 13+: anotar se o sistema mostra o aviso de clipboard; selecionar e copiar o código pelo toque longo também funciona.
- [ ] NÃO EXECUTADO (precisa de aparelho) Acompanhamento: código, copiar, relatos, dias em aberto, fila (com "Demonstração"), timeline com os selos nas etapas inventadas, "Ver no mapa" abre o mapa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Sem rede (modo avião) o fluxo continua igual (o protótipo não usa rede): confirmar que nada tenta conectar.

## 9. Navegação e "Meus protocolos"

- [ ] NÃO EXECUTADO (precisa de aparelho) Bottom nav "Mapa" / "Meus protocolos": a troca preserva a região e a seleção do mapa; o fluxo de registro e o acompanhamento abrem em tela cheia, sem a nav.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Meus protocolos" lista o código enviado nesta sessão (mais recente primeiro) e tocar abre o acompanhamento; sem códigos mostra o estado vazio com "Registrar ocorrência".
- [ ] NÃO EXECUTADO (precisa de aparelho) Fechar o app pelos recentes (encerrar o processo) e reabrir: "Meus protocolos" volta vazia (A-7: só em memória), e o aviso da lista diz isso.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Cancelar" com rascunho sujo pede "Descartar ocorrência?" (Manter/Descartar); o botão/gesto de voltar do sistema na captura suja pede a mesma confirmação.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Ver no mapa" abre a aba Mapa. Limitação conhecida: só seleciona a demanda se o id coincidir com a lista do mapa (nos mocks quase nunca coincide); confirmar que não quebra.
- [ ] NÃO EXECUTADO (precisa de aparelho) R-10: pinos do mapa sobrepostos (a ±550 m do centro): anotar se algum pino fica inalcançável no aparelho; a lista continua acessível.
- [ ] NÃO EXECUTADO (precisa de aparelho) R-11: mapa com o sheet em paisagem ou tela pequena: anotar se o sheet colapsa a 0.

## 10. Acessibilidade, escala de texto e orientação

- [ ] NÃO EXECUTADO (precisa de aparelho) Escala de fonte do sistema no máximo (Android "Tamanho da fonte" e "Tamanho de exibição" maiores; iOS "Texto maior" e "Texto em negrito"): nenhuma tela do fluxo corta texto, sobrepõe ou perde botão; todo botão fica alcançável (rolando).
- [ ] NÃO EXECUTADO (precisa de aparelho) TalkBack (Android): percorrer captura, Detalhes, Ajustar pino, Duplicidade, Protocolo, Acompanhamento e Meus protocolos. Obturador anunciado como "Tirar foto", flash/galeria/voltar com rótulo, pill de GPS lida ao mudar, código lido caractere a caractere, botões "É o mesmo problema" distinguíveis pela distância, "Demonstração" lido.
- [ ] NÃO EXECUTADO (precisa de aparelho) VoiceOver (iOS): mesmo roteiro; foco em ordem lógica e pino do "Ajustar pino" ajustável (valor "deslocado N metros").
- [ ] NÃO EXECUTADO (precisa de aparelho) Alvos de toque confortáveis (>= 48 dp) em todos os botões e itens da lista, no aparelho real menor que se tiver.
- [ ] NÃO EXECUTADO (precisa de aparelho) Orientação: girar o aparelho no mapa e em cada etapa do fluxo; anotar o que quebra (o protótipo é pensado para retrato). Girar durante a captura não pode perder o rascunho nem travar a câmera.
- [ ] NÃO EXECUTADO (precisa de aparelho) Tela pequena (aprox. 360x640) e tela grande/dobrável: sem overflow.
- [ ] NÃO EXECUTADO (precisa de aparelho) Tema escuro do sistema ligado: o app continua legível (o protótipo só tem tema claro).

## 11. Resultado

- [ ] NÃO EXECUTADO (precisa de aparelho) Todos os itens acima executados e anotados em Android e iPhone.
- [ ] NÃO EXECUTADO (precisa de aparelho) Falhas abertas viram tarefas ou entradas em `docs/DECISIONS.md` / spec, com o aparelho e a versão do SO.
