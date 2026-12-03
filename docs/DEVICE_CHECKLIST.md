# Checklist de verificação manual em aparelho

Escopo: protótipo do fluxo completo (spec `docs/specs/2026-11-16-prototipo-fluxo-completo.md`, T18, R-4) e mapa real navegável (spec `docs/specs/2026-11-17-mapa-real-navegavel.md`, seção 11). Câmera, GPS, galeria, tiles e permissões nativas só se verificam em aparelho real: os testes automatizados usam fakes.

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
- [ ] NÃO EXECUTADO (precisa de aparelho) Permissões do APK de release (`aapt2 dump permissions app-release.apk`): somente `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET` (tiles do mapa, ADR-005), `ACCESS_NETWORK_STATE` e `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (permissão de assinatura do androidx). Sem `ACCESS_BACKGROUND_LOCATION`, `RECORD_AUDIO`, `READ_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`.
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
- [ ] NÃO EXECUTADO (precisa de aparelho) Sem rede (modo avião) o registro e o acompanhamento continuam iguais. A única rede do app são os tiles do mapa (seção 11): confirmar que o resto não tenta conectar.

## 9. Navegação e "Meus protocolos"

- [ ] NÃO EXECUTADO (precisa de aparelho) Bottom nav "Mapa" / "Meus protocolos": a troca preserva a origem (posição ou demonstração) e a seleção do mapa; o fluxo de registro e o acompanhamento abrem em tela cheia, sem a nav.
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

## 11. Mapa real e localização do mapa

Specs: `docs/specs/2026-11-17-mapa-real-navegavel.md` (Test plan, "Só em aparelho") e `docs/specs/2026-11-18-redesign-cidadao-mapa.md` (Test plan, "Manual em aparelho"; T14, T17, T18). Android físico é obrigatório; iOS quando houver Mac. Os testes usam fakes de tiles e de geocodificação, então nada aqui foi provado em rede real. Nenhum item desta seção foi executado.

### Chave e provedor de tiles

- [ ] NÃO EXECUTADO (precisa de aparelho) Sem `MAP_TILE_KEY` (execução ou build sem o define): o mapa cai no OSM de demonstração, com o selo "Demonstração" visível e a atribuição "© OpenStreetMap contributors".
- [ ] NÃO EXECUTADO (precisa de aparelho) Com `--dart-define=MAP_TILE_KEY=<chave>` (a chave é informada só na execução; nunca escrevê-la neste arquivo, no repositório ou em anotações de rodada): os tiles MapTiler Streets v2 carregam na tela 01 (trocado de Pastel para Streets v2 por decisao do usuario em 2026-11-19 (pastel ficou sem vida)) (estilo claro, ruas, água, parques).
- [ ] NÃO EXECUTADO (precisa de aparelho) Com a chave ativa, a atribuição exigida pelo MapTiler e pelo OpenStreetMap fica visível e legível; anotar o texto exato exibido (pendência de atribuição em `docs/DEPENDENCIES.md`).
- [ ] NÃO EXECUTADO (precisa de aparelho) Chave errada (texto trocado) ou sem cota: o app não trava nem mostra exceção; anotar se aparece o aviso "Mapa indisponível" ou só o fundo neutro.
- [ ] NÃO EXECUTADO (precisa de aparelho) O campo de busca aparece só com `MAP_TILE_KEY` ou `GEOCODING_KEY`; sem nenhuma das duas o campo some (ver "Busca de endereço").

### Tiles e rede

- [ ] NÃO EXECUTADO (precisa de aparelho) Release com rede (`flutter build apk --release --dart-define=MOCK_MODE=true`): os tiles carregam na tela 01 (ruas, água, parques), sem quadrados cinza.
- [ ] NÃO EXECUTADO (precisa de aparelho) User-Agent aceito pelo servidor de tiles: nenhum 401 ou 403 com rede normal, com e sem `MAP_TILE_KEY`. Se houver aviso de falha com rede boa, anotar aparelho e horário. O app não registra erro de tile; a causa (ex.: bloqueio pelo `User-Agent` `flutter_map (com.example.repara)`, Q8, ou chave recusada) só se investiga com proxy de depuração, fora do app.
- [ ] NÃO EXECUTADO (precisa de aparelho) Modo avião (AC-6) com o mapa aberto: fundo neutro, pinos e o ponto do usuário continuam visíveis, aparece "Mapa indisponível. Verifique sua conexão". Tocar no aviso o dispensa. Sem exceção na tela e sem travamento.
- [ ] NÃO EXECUTADO (precisa de aparelho) Modo avião depois de fechar e reabrir o app: nenhum tile de antes aparece (cache em disco desligado; só memória).
- [ ] NÃO EXECUTADO (precisa de aparelho) Voltar a conexão, mover o mapa e tocar no aviso: os tiles carregam e o aviso some.
- [ ] NÃO EXECUTADO (precisa de aparelho) `adb logcat` com o mapa carregado e com tiles falhando: nenhuma URL z/x/y, nenhuma coordenada, nenhuma chave `MAP_TILE_KEY` e nenhum texto de exceção de rede aparece.
- [ ] NÃO EXECUTADO (precisa de aparelho) Build de debug com chave (`flutter run --dart-define=MAP_TILE_KEY=<chave>`): no console do Flutter, no `adb logcat` e no console do Xcode, nenhuma URL de tile (com `z/x/y` ou com a chave) aparece, nem em aviso de falha de tile nem em `toString` de coordenada. Anotar o que o console mostra ao carregar e ao falhar.

### Permissão e localização do mapa

- [ ] NÃO EXECUTADO (precisa de aparelho) Primeiro uso, sem permissão concedida: abrir o app não mostra diálogo do sistema (AC-7). O mapa mostra a região de demonstração com o cartão "Permita a localização para ver o mapa onde você está; só enquanto o app está aberto", com "Permitir localização" e "Agora não".
- [ ] NÃO EXECUTADO (precisa de aparelho) "Permitir localização" abre o diálogo do sistema. Conceder: o mapa centra na posição (zoom 16), o pill vira "Perto de você" e as demandas recarregam ao redor da posição, com o selo "Demonstração".
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar no diálogo (negação simples): o cartão continua. Sair e voltar à aba Mapa não abre novo diálogo.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Agora não": o cartão some e o pill mostra "Região de demonstração · Porto Alegre" com "Usar minha localização". Sair e voltar à aba não traz o cartão de volta; "Usar minha localização" abre o diálogo.
- [ ] NÃO EXECUTADO (precisa de aparelho) Negar "para sempre" (Android: "Não perguntar novamente"; iOS: negar): cartão "A permissão de localização está bloqueada..." com "Abrir configurações", que leva às configurações do app. Conceder lá e voltar ao app: o mapa vai para a posição sozinho, centra e recarrega as demandas uma vez.
- [ ] NÃO EXECUTADO (precisa de aparelho) GPS desligado: cartão "A localização do aparelho está desligada..." com "Ativar localização", que abre as configurações de localização do sistema. Ligar o GPS e voltar ao app: o mapa vai para a posição sozinho.
- [ ] NÃO EXECUTADO (precisa de aparelho) Sem primeira leitura (ex.: ambiente fechado): depois de até 20 s, "Não foi possível obter sua localização agora" com "Tentar de novo". Tocar mostra "Tentando…" por alguns segundos e pede a leitura de novo. Anotar o tempo até a primeira leitura ao ar livre e em ambiente fechado.
- [ ] NÃO EXECUTADO (precisa de aparelho) Antes da primeira leitura: "Obtendo sua localização…" no cartão do mapa, e o mapa não mostra Porto Alegre nem pula para lá e volta (AC-11).
- [ ] NÃO EXECUTADO (precisa de aparelho) Leitura única (AC-12): com o mapa já na posição do usuário, o ícone de localização do sistema não fica ativo (Android: indicador de localização; iOS: seta). Trocar para "Meus protocolos" e voltar não reativa o GPS.
- [ ] NÃO EXECUTADO (precisa de aparelho) Com o mapa ainda sem posição, trocar para "Meus protocolos" ou mandar o app para segundo plano apaga o ícone de localização do sistema. Ao voltar à aba Mapa (ou ao app), a leitura retoma.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Registrar" antes da primeira leitura (ou com o mapa em demonstração): a captura abre e o mapa para de ler. Ao voltar do registro (Cancelar, ou "Voltar ao mapa" depois do protocolo), o mapa retoma a leitura se ainda não tem a posição; nada trava.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Centralizar no meu local" com posição: a câmera vai até a leitura nova. Até 1000 m da origem, as demandas não recarregam; acima disso, recarregam ao redor da nova posição (AC-3).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Centralizar no meu local" em demonstração: faz a ação principal do cartão (pode abrir o diálogo do sistema, desvio A-5 da spec). Confirmar se é aceitável para o produto.

### Gestos e câmera

- [ ] NÃO EXECUTADO (precisa de aparelho) Arrastar (pan) e pinça fluidos, sem travar. Pinça além de zoom 4 ou 19 para de mudar. Duplo toque aproxima (AC-2).
- [ ] NÃO EXECUTADO (precisa de aparelho) Girar com dois dedos não gira o mapa (norte sempre para cima).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Aproximar" e "Afastar": o zoom acontece em torno do centro da faixa visível; toques rápidos em sequência somam. TalkBack/VoiceOver leem "Aproximar", "Afastar" e "Centralizar no meu local"; alvos de 48 dp.
- [ ] NÃO EXECUTADO (precisa de aparelho) Tocar um pino seleciona a demanda, anima a câmera até ela e deixa o pino acima do sheet (AC-18). Tocar um card faz o mesmo e recolhe o sheet. "Ver no mapa" (Acompanhamento) centra do mesmo jeito.
- [ ] NÃO EXECUTADO (precisa de aparelho) Pinos: a ponta fica no ponto da coordenada ao dar zoom e arrastar (AC-16); nenhum pino preso à borda; o pino selecionado fica por cima dos outros.
- [ ] NÃO EXECUTADO (precisa de aparelho) Halo de precisão e ponto do usuário: o halo muda de tamanho com o zoom (raio em metros) e o ponto continua na posição.

### Atribuição, layout e telas reais

- [ ] NÃO EXECUTADO (precisa de aparelho) Atribuição do provedor ativo (OSM ou MapTiler) legível e sempre visível em 360×640 com escala de texto 1.3 e 2.0, e nunca coberta por CTA, chips, controles, ficha, resultados da busca nem teclado aberto (AC-13 do redesign).
- [ ] NÃO EXECUTADO (precisa de aparelho) Mapa em tela cheia atrás do cabeçalho e do pill: o wordmark "Repara" continua legível sobre os tiles, sem faixa sem mapa no topo, com barra de status e notch.
- [ ] NÃO EXECUTADO (precisa de aparelho) Controles (Aproximar, Afastar, Centralizar) e cartão de permissão não ficam atrás do sheet, do CTA nem do pill em aparelho real. Com texto grande e tela curta, a coluna de controles rola.
- [ ] NÃO EXECUTADO (precisa de aparelho) CTA "Registrar problema" (pill centralizado na base) visível e tocável com o mapa, com a ficha aberta e com o campo de busca aberto. Anotar se a ficha cobre o CTA (decisão em aberto, ver "Ficha da demanda").
- [ ] NÃO EXECUTADO (precisa de aparelho) Em 360×640 com escala 2.0, o pill, o cartão de permissão, o aviso de tiles e a atribuição não cortam texto nem têm overflow.
- [ ] NÃO EXECUTADO (precisa de aparelho) Demandas de demonstração: pinos, cartões e ficha mostram "Demonstração"; nenhum endereço real de Porto Alegre aparece no mapa, na ficha ou na busca (todos dizem "Local de demonstração"). Anotar se algum pino (raio de 2 km) fica sobreposto ou inalcançável em zoom 16 (R-10).

### Nitidez, fade e fluidez

- [ ] NÃO EXECUTADO (precisa de aparelho) Nitidez @2x: em aparelho de tela densa (devicePixelRatio >= 2), nomes de rua nítidos, sem serrilhado perceptível. Anotar modelo e densidade.
- [ ] NÃO EXECUTADO (precisa de aparelho) Nitidez @1x: em aparelho ou emulador de densidade 1x, os tiles ficam legíveis, sem borrão grosseiro. Anotar modelo e densidade.
- [ ] NÃO EXECUTADO (precisa de aparelho) Fade: os tiles surgem com transição suave ao carregar e ao arrastar, sem piscar o mapa inteiro; ao dar zoom não há recriação visível do mapa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Fundo do mapa com o tom neutro do design (sem saturação forte), com OSM demo e com MapTiler.
- [ ] NÃO EXECUTADO (precisa de aparelho) Pan e zoom fluidos com 50+ pinos (layout de demonstração, zoom 14 a 18) em Android modesto: anotar modelo, versão do Android e se há engasgos perceptíveis. Os clusters são recalculados só ao fim do movimento e na troca de zoom inteiro; anotar se a troca de cluster aparece como piscada.
- [ ] NÃO EXECUTADO (precisa de aparelho) Animações reduzidas ligadas no sistema ("Remover animações" no Android, "Reduzir movimento" no iOS): a câmera e o fade não animam além do necessário (AC-20).

### Pinos, clusters e ponto do usuário

- [ ] NÃO EXECUTADO (precisa de aparelho) Pino: cápsula branca com círculo de 28 dp na cor da categoria e glifo branco; contagem de relatos quando há mais de um. Conferir cores com o design.
- [ ] NÃO EXECUTADO (precisa de aparelho) Ponta do pino no ponto da coordenada ao dar zoom e arrastar (erro de no máximo 1 px); nenhum pino preso à borda.
- [ ] NÃO EXECUTADO (precisa de aparelho) Pino selecionado: preenchido na cor da categoria, escala ~1,18, anel branco, desenhado por cima dos outros; o anel fica na ponta do pino, sem deslocar a coordenada.
- [ ] NÃO EXECUTADO (precisa de aparelho) Alvo de toque de pino (>= 48 dp, pino de 56x48 dp): tocar um pino pequeno ou entre dois não seleciona o errado.
- [ ] NÃO EXECUTADO (precisa de aparelho) Cluster (círculo ink, 44 dp; 38 dp com até 9 itens) com a contagem; tocar anima a câmera e enquadra os membros na faixa visível, sem cobrir a atribuição.
- [ ] NÃO EXECUTADO (precisa de aparelho) Cluster no zoom máximo com membros ainda sobrepostos: abre a ficha em modo lista; tocar num item abre a ficha dele; fechar a ficha volta ao mapa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Layout de demonstração com fator 1,5 e pino de 56x48 dp em zoom 16 (AC-17 do mapa anterior): anotar quantos pinos ficam em cluster e se algum pino fica inalcançável (R-10).
- [ ] NÃO EXECUTADO (precisa de aparelho) Ponto do usuário: círculo azul com borda branca e halo, na posição lida; o círculo de precisão aparece em metros e muda de tamanho com o zoom (raio coerente com a precisão reportada).
- [ ] NÃO EXECUTADO (precisa de aparelho) Coordenada do usuário não aparece em nenhum texto, semântica ou log (AC-9): TalkBack/VoiceOver não leem nenhuma coordenada (anotar o rótulo lido).

### Filtros por categoria

- [ ] NÃO EXECUTADO (precisa de aparelho) Chips "Todas", "Buraco", "Esgoto", "Poste caído", "Dejeto" com ponto colorido; seleção única; TalkBack/VoiceOver leem "selecionado" no chip ativo.
- [ ] NÃO EXECUTADO (precisa de aparelho) O filtro vale para pinos e clusters ao mesmo tempo.
- [ ] NÃO EXECUTADO (precisa de aparelho) Filtro sem resultado: card flutuante "Nenhuma demanda de <categoria> por perto" com "Ver todas", que volta a "Todas".
- [ ] NÃO EXECUTADO (precisa de aparelho) Chips com texto grande (2.0) rolam na horizontal e não cortam o rótulo.

### Ficha da demanda (m03)

- [ ] NÃO EXECUTADO (precisa de aparelho) Tocar um pino abre a ficha (raio 28 no topo, véu sobre o mapa) com glifo, categoria, "Local de demonstração", botão "Fechar", "N relatos de cidadãos", "N dias desde o primeiro relato", linha do tempo com datas (`dd MMM`, pt-BR), "Protocolo da prefeitura" (número ou "Ainda não emitido") e a nota "As fotos enviadas não ficam públicas.".
- [ ] NÃO EXECUTADO (precisa de aparelho) Pills de status com as cores do design: Aberta, Em andamento, Resolvida, Rejeitada; "Encaminhada" não aparece em nenhum lugar.
- [ ] NÃO EXECUTADO (precisa de aparelho) Ao abrir a ficha, a câmera desloca pouco e o pino selecionado fica visível acima da ficha (não some atrás dela); anotar o tamanho do deslocamento.
- [ ] NÃO EXECUTADO (precisa de aparelho) Ao fechar a ficha, a câmera volta com deslocamento pequeno, sem pular para outra região.
- [ ] NÃO EXECUTADO (precisa de aparelho) Fechar a ficha de quatro jeitos limpa a seleção e devolve o mapa: botão "Fechar", toque no véu, arrastar a alça para baixo e voltar do sistema (AC-15).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Também vi este problema" abre a captura com o mesmo descarte de rascunho do CTA "Registrar problema".
- [ ] NÃO EXECUTADO (precisa de aparelho) "Ver no mapa" (Acompanhamento) seleciona a demanda, centra a câmera e abre a ficha.

### Busca de endereço (m02, T17)

- [ ] NÃO EXECUTADO (precisa de aparelho) Com chave, o campo de busca aparece no topo do mapa, abaixo do selo "Demonstração". Sem chave, o campo não aparece e o mapa segue normal.
- [ ] NÃO EXECUTADO (precisa de aparelho) Menos de 3 caracteres: sem resultados e sem mensagem de erro.
- [ ] NÃO EXECUTADO (precisa de aparelho) Debounce (450 ms): os resultados aparecem depois de parar de digitar, não a cada tecla; anotar o atraso percebido.
- [ ] NÃO EXECUTADO (precisa de aparelho) Busca por rua e por bairro de Porto Alegre retorna resultados com viés para a posição do mapa; anotar o que volta.
- [ ] NÃO EXECUTADO (precisa de aparelho) Teclado aberto: campo, resultados e atribuição são reposicionados e nada fica coberto; a lista de resultados rola.
- [ ] NÃO EXECUTADO (precisa de aparelho) Escolher um resultado: a câmera anima até o ponto; anotar se os resultados fecham e se o campo é limpo.
- [ ] NÃO EXECUTADO (precisa de aparelho) Busca sem resultados: mensagem de vazio em pt-BR (anotar o texto exato) e sem travamento.
- [ ] NÃO EXECUTADO (precisa de aparelho) Modo avião com a busca: mensagem de erro tratada, sem exceção na tela; anotar o texto e se há nova tentativa.
- [ ] NÃO EXECUTADO (precisa de aparelho) Limpar o campo fecha os resultados; abrir a ficha ou a lista de um cluster fecha a busca.
- [ ] NÃO EXECUTADO (precisa de aparelho) O texto digitado na busca não aparece em `adb logcat` nem no console do Xcode (AC-22).

### Ajuste do pino no mapa real (m06, T13)

- [ ] NÃO EXECUTADO (precisa de aparelho) "Ajustar" abre o mapa real com o pino fixo no centro; arrastar o mapa move o local, sem mover o pino.
- [ ] NÃO EXECUTADO (precisa de aparelho) A ponta do pino fica exatamente no centro da tela em 360x640 e em tela maior.
- [ ] NÃO EXECUTADO (precisa de aparelho) Círculo de precisão do GPS e ponto "GPS" visíveis; o texto "A N m do ponto que o GPS marcou" atualiza ao arrastar.
- [ ] NÃO EXECUTADO (precisa de aparelho) Arrasto preciso: deslocamentos pequenos (1 a 5 m) aparecem no texto com precisão coerente.
- [ ] NÃO EXECUTADO (precisa de aparelho) Limite de 100 m: além disso, "Confirmar local" fica desabilitado com aviso; voltar para dentro do limite reabilita o botão.
- [ ] NÃO EXECUTADO (precisa de aparelho) Botões de passo N/S/L/O (10 m) funcionam e respeitam o limite; anotar se são alcançáveis com texto grande.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Voltar para a posição do GPS" recentra no GPS sem confirmar nada.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Confirmar local" atualiza o local do rascunho; "Cancelar" ou voltar não altera nada.
- [ ] NÃO EXECUTADO (precisa de aparelho) Ajuste sem leitura de GPS: anotar o comportamento (R-12).

### Tipografia e glifos

- [ ] NÃO EXECUTADO (precisa de aparelho) Figtree (variável, 400 a 800): pesos visivelmente distintos (títulos em 800, corpo em 400); se a fonte cair no padrão do sistema, anotar.
- [ ] NÃO EXECUTADO (precisa de aparelho) Acentos e cedilha pt-BR (ç, ã, é, ê) sem glifo faltando (quadrado ou interrogação).
- [ ] NÃO EXECUTADO (precisa de aparelho) Glifos de categoria comparados a `Cidadao.dc.html`: buraco, esgoto, poste caído e dejeto reconhecíveis no pino de 28 dp e no chip; anotar divergências de forma.
- [ ] NÃO EXECUTADO (precisa de aparelho) Anel branco do pino selecionado e sombra do CTA aparecem com o contraste do design, em tema claro.

### Entrar, Conta e abas

- [ ] NÃO EXECUTADO (precisa de aparelho) Primeira abertura (sem acesso liberado): a tela Entrar aparece antes do mapa; sem diálogo do sistema (AC-7).
- [ ] NÃO EXECUTADO (precisa de aparelho) "Continuar sem conta" leva ao mapa; o botão "voltar" do sistema no mapa fecha o app, não volta para Entrar.
- [ ] NÃO EXECUTADO (precisa de aparelho) Entrar com Google: toque mostra "Entrar com Google ainda não está disponível nesta versão de demonstração." e nada mais acontece.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Criar conta": mostra "Criar conta ainda não está disponível nesta versão de demonstração." (texto exato anotado).
- [ ] NÃO EXECUTADO (precisa de aparelho) Entrar e Conta mostram o selo "Demonstração".
- [ ] NÃO EXECUTADO (precisa de aparelho) Aba "Conta": estado anônimo; botão Google e a caixa "Levar os N registros" desabilitados.
- [ ] NÃO EXECUTADO (precisa de aparelho) Fechar o app pelos recentes e reabrir: a tela Entrar volta (acesso só em memória, T18).
- [ ] NÃO EXECUTADO (precisa de aparelho) Rótulo "Meus protocolos" na barra de abas, com "Conta" ao lado, sem corte nem quebra feia com escala 1.3 e 2.0.

### Acessibilidade e escala no mapa

- [ ] NÃO EXECUTADO (precisa de aparelho) Escala de texto 1.3 e 2.0 no mapa, na ficha, na busca e no ajuste do pino: sem overflow, sem botão escondido, tudo alcançável rolando.
- [ ] NÃO EXECUTADO (precisa de aparelho) TalkBack (Android) no mapa: pino lido como "<Categoria>, N relatos; Demonstração"; cluster lido como "N demandas nesta região. Aproximar"; "Aproximar", "Afastar" e "Centralizar no meu local" com rótulo e alvo de 48 dp.
- [ ] NÃO EXECUTADO (precisa de aparelho) TalkBack na ficha (ordem de foco, "Fechar" anunciado), na busca (campo rotulado, resultados lidos) e no ajuste (pino com valor "deslocado N metros").
- [ ] NÃO EXECUTADO (precisa de aparelho) VoiceOver (iOS): o mesmo roteiro de mapa, ficha, busca e ajuste, com foco em ordem lógica.

### Entrada, localização e leque (spec 2026-11-28, ADR-008)

- [ ] NÃO EXECUTADO (precisa de aparelho) m12 "Pedir localização" (`/localizacao`) aparece ao tocar Entrar; diálogo do SO em Android e iOS: "Permitir" leva ao mapa com a posição do usuário.
- [ ] NÃO EXECUTADO (precisa de aparelho) m12: negar uma vez, depois "Agora não" leva a m13 "Sem localização" na aba Mapa; a m12 não reaparece na mesma execução do app.
- [ ] NÃO EXECUTADO (precisa de aparelho) m12: negar sempre (Android "não perguntar de novo" e iOS "Não permitir") leva a m13; voltar das configurações com a permissão concedida atualiza o mapa.
- [ ] NÃO EXECUTADO (precisa de aparelho) m13: campo de busca desabilitado num build sem `GEOCODING_KEY`/`MAP_TILE_KEY`; com chave, busca e lugar escolhido aparecem; "Usar minha localização" pede a permissão de novo.
- [ ] NÃO EXECUTADO (precisa de aparelho) "Ver no mapa" de uma demanda funciona sem localização (m13 com o lugar, sem a posição do usuário).
- [ ] NÃO EXECUTADO (precisa de aparelho) Clusters: anel com as cores das categorias; toque em cluster separável aproxima; cluster de até 8 abre o leque (com véu); mais de 8 abre a lista.
- [ ] NÃO EXECUTADO (precisa de aparelho) Leque: pílulas com os dedos e com leitor de tela; fecha pelo véu, pelo botão voltar do sistema e ao escolher uma pílula.
- [ ] NÃO EXECUTADO (precisa de aparelho) Botão Google (logo "G" oficial, desenhado em `CustomPainter`) nítido em 1x e 3x, sem texto cortado com escala 2.0.
- [ ] NÃO EXECUTADO (precisa de aparelho) Tiles OSM sem filtro de cor (cores originais) e tiles MapTiler (Streets v2), com atribuição visível.

## 11b. Login Google (spec 2026-11-22, T18)

O que o dono precisa fornecer antes (nada disso existe no repositório e nada foi inventado):
- OAuth Web client id (o `GOOGLE_CLIENT_ID` do backend): vai no app por `--dart-define=GOOGLE_CLIENT_ID=<id>` e é o `serverClientId` do plugin. Sem ele o botão fica desabilitado (e o backend responde `503 LOGIN_GOOGLE_INDISPONIVEL`).
- Android: um cliente OAuth do tipo Android no Google Cloud para o `applicationId` FINAL e o SHA-1 do certificado de assinatura (debug e release). O `applicationId` ainda é `com.example.repara` (bloqueio: não alterado); com ele só funciona para teste com o SHA-1 de debug registrado. Não há `google-services.json` nem alteração de Gradle: o plugin recebe o `serverClientId` por código.
- iOS: o iOS client id e o URL scheme (client id invertido) em `Info.plist` (`GIDClientID` e `CFBundleURLTypes`). NÃO adicionado: o iOS client id não existe. Sem Xcode no Windows, o iOS não foi compilado.

Itens (todos NÃO EXECUTADO, precisam de aparelho com Google Play e do client id real):
- [ ] NÃO EXECUTADO Com `GOOGLE_CLIENT_ID` e backend com o mesmo id: "Continuar com o Google" abre o seletor de contas, vincula e a conta mostra nome e e-mail.
- [ ] NÃO EXECUTADO O seletor de contas aparece de novo na tentativa seguinte (o app sai da sessão Google do plugin após obter o token).
- [ ] NÃO EXECUTADO Cancelar o seletor não mostra erro. Sem conta Google no aparelho: mensagem de indisponível.
- [ ] NÃO EXECUTADO O nonce chega ao backend: o vínculo não retorna `401 TOKEN_GOOGLE_INVALIDO` (a 7.x só aceita o nonce em `initialize`, chamado a cada tentativa, o que a documentação do plugin não recomenda: confirmar que não há efeito colateral).
- [ ] NÃO EXECUTADO Nenhum log (`adb logcat`) com token, e-mail ou conta.

## 11c. Emulador contra o backend local (MB-2)

Preparar o backend (repositório `C:\repara\backend\repara-backend`, Git Bash, passos em `tools/be0/README.md`, seção "Setup"):
1. Docker Desktop ligado. Subir banco e MinIO (passo 2 do README; banco em `127.0.0.1:5433`, MinIO em 9000).
2. Gerar o jar e os segredos efêmeros (passos 6 e 7).
3. Subir a app: `BE0_DIR=<pasta fora do repo> bash tools/be0/app-start.sh min`. Ela escuta só em `127.0.0.1:8090`; o emulador chega nela por `10.0.2.2`.
   - No perfil `min` não há Google (o botão fica desabilitado) e o matching chama o stub da Voyage em `127.0.0.1:18081`: sem o `StubVoyage.java` rodando, os relatos ficam em `RECEBIDA`/`PROCESSANDO`. Para ver a demanda nascer, subir o stub antes (README, "Use").
4. Para parar: `BE0_DIR=... bash tools/be0/app-stop.sh`.

Rodar o app pelo Android Studio: configuração **"Repara - backend local"** (`.run/`), que já passa `MOCK_MODE=false` e `API_BASE_URL=http://localhost:8090`, com o aparelho (não "Windows (desktop)") selecionado. A configuração `main.dart` padrão roda em mock. O `adb reverse tcp:8090 tcp:8090` roda sozinho ao fim de todo build debug/profile (tarefa Gradle `adbReverseBackend` em `android/app/build.gradle.kts`; falhas são ignoradas): o redirecionamento se perde quando o adb reinicia ou o cabo é reconectado, e o próximo Run o recria. Sintoma de redirecionamento ausente: "Sem conexão com a internet" no mapa com os tiles carregando.

Pela linha de comando: `flutter run --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://10.0.2.2:8090`. O `http` só é aceito em debug/profile e só para `10.0.2.2`, `localhost` e `127.0.0.1` (`network_security_config.xml` de debug e profile). Aparelho físico: `adb reverse tcp:8090 tcp:8090` e `API_BASE_URL=http://localhost:8090`.

Itens:
- [ ] NÃO EXECUTADO "Continuar sem conta" e abrir o mapa: a sessão anônima é criada sem erro (primeira chamada autenticada).
- [ ] NÃO EXECUTADO O mapa carrega demandas de `GET /demandas` na região visível (a carga sintética do BE-0 fica em lat −23.5, lng −46.6; em outra região o mapa vem vazio, o que é correto).
- [ ] NÃO EXECUTADO Ficha de uma demanda abre com o histórico; uma demanda removida/rejeitada mostra "não está mais disponível", não um erro genérico.
- [ ] NÃO EXECUTADO Registrar com 1 e com 5 fotos: tela de protocolo com o código `RPR-XXXX-XXXX`. Repetir o envio após cortar a rede no meio: o mesmo código volta (Idempotency-Key), sem registro duplicado.
- [ ] NÃO EXECUTADO Pino ajustado a mais de 90 m é barrado no app; abaixo disso o envio passa.
- [ ] NÃO EXECUTADO "Meus protocolos" lista os registros; com mais de 20, "carregar mais" pagina sem repetir itens.
- [ ] NÃO EXECUTADO "Consultar código" com um código válido abre o acompanhamento; código inexistente mostra "não encontrado"; após 3 seguidos aparece o aviso de bloqueio.
- [ ] NÃO EXECUTADO Acompanhamento depois de uma mudança no painel (reabrir, separar, corrigir categoria): a linha do tempo não quebra e a etapa atual bate com o status.
- [ ] NÃO EXECUTADO Parar o backend com o app aberto: mensagens de falha em pt-BR, sem URL, token ou corpo do servidor; ao religar, "Tentar novamente" funciona.
- [ ] NÃO EXECUTADO Esperar mais de 15 min (expiração do access token) e usar o app: o refresh acontece sem pedir nada ao usuário.
- [ ] NÃO EXECUTADO Sair (logout em Conta): a próxima ação cria uma nova sessão anônima.
- [ ] NÃO EXECUTADO `adb logcat` sem token, `installationId`, coordenada ou código completo.

## 12. Resultado

- [ ] NÃO EXECUTADO (precisa de aparelho) Todos os itens acima executados e anotados em Android e iPhone.
- [ ] NÃO EXECUTADO (precisa de aparelho) Falhas abertas viram tarefas ou entradas em `docs/DECISIONS.md` / spec, com o aparelho e a versão do SO.
