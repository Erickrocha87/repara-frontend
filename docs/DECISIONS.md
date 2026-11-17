# Architecture decisions

Short records of durable decisions, newest first. One entry per decision.
Task history does not belong here.

## ADR-003: Origem do local da ocorrência no fluxo de registro
- Date: 2026-11-17
- Status: accepted
- Context: a captura grava a coordenada junto com a foto (spec `2026-11-16-prototipo-fluxo-completo`, AC-9, AC-10, AC-14, AC-15). Achados de revisão (segurança M-1, M-2, L-1 a L-3) pediram regras explícitas.
- Decision:
  - A galeria usa a posição ATUAL do aparelho, não a de onde a foto foi tirada; Detalhes avisa isso ("Local: sua posição atual, mesmo em fotos da galeria"). Um backend futuro pode registrar a origem "galeria" no envio.
  - "Refazer foto" limpa foto e localização (coordenada, leitura do GPS, precisão e origem) e mantém categoria e descrição; a captura relê o GPS. O "voltar" de Detalhes preserva tudo.
  - Uma leitura nova do GPS não sobrescreve um ajuste manual do pino (origem "ajustada"); o ajuste só cai ao limpar a localização ou descartar o rascunho.
  - O deslocamento do pino é limitado a 100 m da leitura do GPS na tela de ajuste E em `ReportDraftController.ajustarLocalizacao` (defesa em profundidade).
- Consequences: o backend futuro NÃO deve confiar no cliente: deve revalidar o deslocamento (<= 100 m da leitura do GPS, o que exige receber a leitura original ou a distância), o EXIF e o tamanho da foto e o tamanho/conteúdo da descrição (L-2, L-3). Hoje o protótipo não envia nada (sem backend); `docs/API_CONTRACT.md` segue sem contrato.

## ADR-002: Pacotes camera, image_picker e geolocator e permissões nativas mínimas
- Date: 2026-11-16
- Status: accepted (aprovação explícita do usuário para estes três pacotes e nenhum outro)
- Context: o fluxo de reporte precisa de preview e captura de foto, escolha de foto da galeria e posição GPS com precisão (spec `2026-11-16-prototipo-fluxo-completo`, T8/T9, AC-23). Não há alternativa no SDK Flutter.
- Decision:
  - Adicionar `camera`, `image_picker` e `geolocator` (versões resolvidas em `docs/DEPENDENCIES.md`). Não adicionar `permission_handler` (os três plugins já tratam permissão) nem `geocoding`.
  - Android: o app declara 3 permissões (`CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`). O APK de release também traz, por dependências transitivas (androidx/play-services), `ACCESS_NETWORK_STATE` e a permissão de assinatura `com.example.repara.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (lista real em `docs/DEPENDENCIES.md`). Decisão explícita: manter `ACCESS_NETWORK_STATE` (permissão normal, concedida na instalação, só lê o estado da rede, sem dado pessoal; removê-la arriscaria quebrar as bibliotecas que a usam e o app ainda precisará dela com o backend). `RECORD_AUDIO` e `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) são declaradas no manifest do plugin `camera_android_camerax` 0.7.6+1; `READ_EXTERNAL_STORAGE` tem origem não localizada nos merges; remoção defensiva (possivelmente implícita por WRITE_EXTERNAL_STORAGE). Todas são removidas com `tools:node="remove"`. Sem localização em segundo plano e sem permissão de armazenamento (o `image_picker` usa o photo picker). `uses-feature` de câmera (inclui `camera.any`, com `tools:replace` porque o plugin `camera` o declara como obrigatório), autofocus e localização com `required="false"`.
  - iOS declara `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription` e `NSMicrophoneUsageDescription`. Esta última é exigida pelo README do `camera` 0.12.2 sem condição, com texto neutro ("não usa o microfone"). Evidência de que o áudio só é pedido com `enableAudio` verdadeiro: `CameraPermissionManager.swift` (`requestAudioPermission`) e os testes do plugin (`CameraPluginCreateCameraTests.swift`: com `enableAudio: false` afirma `requestAudioPermissionCalled == false`). Sem `NSLocationAlways*` e sem adicioná-las.
  - A câmera é sempre inicializada com `enableAudio: false`. A garantia é a T9 sempre passar `enableAudio: false` ao criar o `CameraController`, com teste que falha se isso mudar.
  - iOS release e localização "sempre": todo build iOS de release deve exportar `BYPASS_PERMISSION_LOCATION_ALWAYS=1` (o projeto usa SPM; o `Package.swift` do `geolocator_apple` 2.4.3 lê a variável de ambiente `BYPASS_PERMISSION_LOCATION_ALWAYS == "1"` e define a macro de compilação). Sem a flag o código de permissão "Sempre" é compilado e o App Store pode exigir `NSLocationAlways*`, que NÃO devem ser adicionadas. Archive feito só pelo Xcode GUI não herda a variável do shell (usar `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa`). Depois de mudar a flag, rodar `flutter clean` (o resultado do SPM fica em cache). Não há script nem CI de release iOS no repositório (`.github/workflows` só tem `flutter-quality.yml`): pendência de release, nenhum CI foi criado.
  - Localização: o `geolocator_android` declara só o serviço com `foregroundServiceType="location"` (`GeolocatorLocationService`), não a permissão `FOREGROUND_SERVICE_LOCATION`. A T9 NÃO pode passar `foregroundNotificationConfig` (isso ativaria o serviço em primeiro plano) e deve cancelar o stream de posição ao ir para segundo plano.
  - `android:allowBackup` está no default (true; o manifest não o define). Deve virar `false` ou ter regras de backup (`dataExtractionRules`/`fullBackupContent`) quando houver persistência local (rascunhos, tokens).
- Consequences:
  - Permissões em tempo de execução são tratadas pelos próprios plugins, em contexto (T9); a UI precisa dos estados negado, negado permanente e serviço desligado.
  - O build iOS não pôde ser feito no ambiente Windows: o `Info.plist` e a compatibilidade de deployment target (15.0) só foram conferidos por leitura dos plugins. Verificação em aparelho físico (Android e iOS) é obrigatória antes de considerar o fluxo pronto.
  - O release Android (`--dart-define=MOCK_MODE=true`) não tem `INTERNET` (só o manifest debug do Flutter a declara); ao integrar backend será preciso declará-la, com nova revisão.
  - Cada pacote novo aumenta a superfície nativa e de atualização; upgrades de major exigem ler o changelog e nova revisão de permissões.
- Nota (flash, AC-10): o `camera` 0.12.2 não informa se o aparelho tem flash, e uma sonda com `setFlashMode` mexe no hardware e dá falso positivo. A sessão real expõe sempre `[desligado, automatico, ligado]` em `CameraPronta.modosFlash`. O AC-10 ("o controle de flash só aparece se o aparelho tiver flash") fica como limitação conhecida, a validar em aparelho físico (aparelhos sem flash podem mostrar o controle sem efeito).
- Nota (T9/T10, localização contínua): a T10 deve cancelar a assinatura de `LocationService.observar()` quando o rascunho fixar a coordenada e ao sair da tela de captura; o GPS contínuo só vale enquanto essa tela está aberta.
- Nota (plataformas): web e desktop não são alvos da captura. No web o `camera_web` devolve blob URL (`dart:io` não funciona) e em desktop não há câmera. Android e iOS são os alvos.
- Pendência de aparelho (cache de temporários): resíduos podem sobrar em falha ao apagar o temporário, processo morto no meio da captura e pastas UUID vazias do `image_picker`; verificar no checklist de aparelho físico.
- Nota (fotos em desktop): em Windows/macOS/Linux o `image_picker` devolve o caminho do arquivo ORIGINAL do usuário. `FotoTemporaria` só apaga o arquivo em Android e iOS (cópia em cache do app); nos demais sistemas só lê, sem apagar.

## ADR-001: Providers do app só têm implementação mock por enquanto
- Date: 2026-11-16
- Status: accepted
- Context: o protótipo (spec `2026-11-16-prototipo-fluxo-completo`) não tem backend, HTTP nem persistência. Os providers de `lib/features/demands/application/demands_providers.dart` (`reparaRepositoryProvider` e os que dependem dele, como `nearbyDemandsControllerProvider`) precisam de uma implementação concreta para o app rodar.
- Decision: `reparaRepositoryProvider` devolve sempre `MockReparaRepository`, com o cenário vindo de `AppConfig.mockScenario` (`--dart-define`). Não existe implementação HTTP, e os providers não escolhem entre mock e real. Testes sobrescrevem o provider com `overrideWithValue`.
- Consequences: o app nunca fala com rede; os dados exibidos são fixtures. Quando houver backend (fora do escopo do protótipo), a troca acontece nesse provider, atrás da interface `ReparaRepository`, sem mudar controllers nem telas. Até lá, nada na UI deve sugerir dados reais.

<!--
## ADR-000: <title>
- Date: YYYY-MM-DD
- Status: proposed | accepted | superseded by ADR-xxx
- Context: why a decision was needed
- Decision: what was chosen
- Consequences: trade-offs and follow-ups
-->
