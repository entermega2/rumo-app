# RUMO — app para quem usa a bengala

App Android (Flutter) da **RUMO Smart Cane**, da SenseLab. Feita para leitor de ecrã (TalkBack),
sem mapa: a informação chega falada e os botões são grandes e de alto contraste.

## O que faz
- **Ligação à bengala por BLE**, com religação automática e aviso por voz se a ligação cair.
  Um serviço em primeiro plano mantém a ligação com o ecrã desligado.
- **Estado da bengala:** bateria, a carregar, Compass Lock, distâncias medidas à frente e em cima.
- **Encontrar a bengala:** faz a bengala apitar.
- **Ajustar a bengala:** intensidade da vibração, distâncias de aviso, sensor de cima, volume, tempo da pergunta de queda.
- **Pedido de ajuda (SOS)** a partir da bengala ou da app.
- **Queda:** "A bengala caiu. Está bem?" por voz (responde-se a falar) e com dois botões enormes;
  sem resposta, envia o alerta.
- **Alertas:** com Firebase, vão para os cuidadores (modo simultâneo ou por prioridade) e a app diz
  quem vai ajudar; sem internet, abre um SMS para os contactos com a localização. Se ninguém
  responder, a bengala toca a sirene e a app oferece **Ligar 112** (abre o marcador).
- **Descrever o ambiente:** câmara + ML Kit no telemóvel (objetos, etiquetas, texto), sem internet,
  com a distância medida pela bengala. Abre também com dois toques no botão da bengala.
- **Partilha de localização** com os cuidadores de 5 em 5 minutos (pode pôr-se em pausa).
- **Modo de demonstração:** simula a bengala e os eventos (queda, SOS, dois toques) para testar sem hardware.

## Compilar
A APK é compilada no **GitHub Actions** a cada `push` para `main`
(`.github/workflows/build-apk.yml`). Fica em **Actions → artefacto RUMO-apk** e em **Releases**.

A pasta `android/` não está no repositório: a CI gera-a com `flutter create` e aplica
`ci/patch_android.py` (permissões, serviço em primeiro plano, minSdk 24, ícone).
Todas as compilações são assinadas com a mesma chave (`ci/rumo-debug.keystore`, chave de testes),
por isso cada versão nova instala por cima da anterior.

Para compilar no PC: `flutter create --org pt.senselab --project-name rumo --platforms android .`,
`python ci/patch_android.py`, `flutter build apk --release`.

### Firebase (opcional)
Sem configuração, a app funciona em modo local (SMS e 112). Para ligar aos cuidadores, criar uma
app Android no projeto Firebase (pacote `pt.senselab.rumo`), ativar **Authentication → Anónimo**
e **Firestore**, publicar `firebase/firestore.rules` e pôr nos *secrets* do repositório:
`FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID`
(e opcionalmente `FIREBASE_STORAGE_BUCKET`). Os valores estão no `google-services.json`.

## Firmware
O contrato BLE (UUIDs e formatos) está em [`docs/GATT.md`](docs/GATT.md).

## Estrutura
```
lib/
  ble/protocol.dart        UUIDs e formatos do GATT
  ble/cane_manager.dart    ligação BLE e modo de demonstração
  services/alert_manager   SOS, queda, escalada, SMS, 112
  services/backend.dart    Firebase (opcional)
  services/scene.dart      descrição do ambiente (ML Kit)
  services/voice.dart      fala e reconhecimento de voz
  ui/                      ecrãs
```

## Limitações conhecidas (protótipo)
- Com a app em segundo plano, a pergunta de queda e o aviso "ninguém respondeu" são só por voz;
  falta uma notificação de ecrã inteiro.
- A descrição do ambiente só funciona com a app aberta (limitação do Android para a câmara).
- O painel dos cuidadores e as Cloud Functions (escalada, "vou ajudar", notificações) são um projeto à parte.
