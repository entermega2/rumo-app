# RUMO — Serviço BLE (contrato entre o firmware e a app)

A app procura aparelhos cujo nome contenha **RUMO** ou que anunciem o serviço abaixo.
Todos os inteiros de 16 bits são **little-endian**. Ligação com LE Secure Connections (bonding).

**Serviço RUMO:** `52554d4f-0000-4000-8000-53454e53454c`

| Característica | UUID | Propriedades | Formato |
|---|---|---|---|
| Status | `52554d4f-0001-4000-8000-53454e53454c` | Read, Notify | 3 bytes (abaixo) |
| Events | `52554d4f-0002-4000-8000-53454e53454c` | Indicate | 4 bytes |
| Configuration | `52554d4f-0003-4000-8000-53454e53454c` | Read, Write | 8 bytes |
| Commands | `52554d4f-0004-4000-8000-53454e53454c` | Write (com resposta) | 1 a 4 bytes |
| Sensor data | `52554d4f-0005-4000-8000-53454e53454c` | Notify | 4 bytes |
| Device info | `0x180A` (padrão) | Read | firmware, hardware |

## Status (Read/Notify)
| Byte | Conteúdo |
|---|---|
| 0 | Bateria, 0–100 % |
| 1 | Flags: b0 a carregar · b1 Compass Lock ativo · b2 falha de sensor · b3 bateria fraca |
| 2 | Estado: 0 ativo · 1 Compass Lock · 2 sleep · 3 a carregar · 4 SOS · 5 verificação de queda · 6 baixo consumo |

Notificar quando muda (e pelo menos a cada 60 s).

## Events (Indicate)
| Byte | Conteúdo |
|---|---|
| 0 | Número de sequência (0–255, incrementa a cada evento) |
| 1 | Tipo (tabela) |
| 2–3 | Parâmetro (p. ex. % de bateria) |

| Tipo | Evento | A app faz |
|---|---|---|
| 1 | SOS (botão 3 s + contagem de 5 s concluída) | Envia o alerta, responde `ACK` com prazo de escalada |
| 2 | Possível queda (bengala caída e imóvel) | Pergunta "Está bem?" por voz e no ecrã; `ACK` com prazo 0 |
| 3 | Queda confirmada (ninguém respondeu na bengala) | Envia o alerta de queda, `ACK` com prazo |
| 4 | Queda cancelada na bengala (botão / levantar a bengala) | Fecha a pergunta |
| 5 | Pedido de descrição (dois toques) | Abre a câmara se a app estiver à frente |
| 6 | Bateria fraca (parâmetro = %) | Aviso por voz |
| 7 | Falha de sensor | Aviso por voz |
| 8 | SOS cancelado na bengala | Cancela o alerta |
| 9 | Bengala caiu (sem confirmação de queda da pessoa) | Aviso por voz |

A app responde sempre com `ACK` (comando 0x01) com o mesmo número de sequência. Se a bengala reenviar
um evento com a mesma sequência (p. ex. depois de religar), a app não cria um segundo alerta.

## Configuration (Read/Write)
| Byte | Conteúdo | Por defeito |
|---|---|---|
| 0 | Intensidade da vibração, 0–100 % | 70 |
| 1–2 | Distância de aviso à frente, cm | 250 |
| 3–4 | Distância de aviso em cima, cm | 150 |
| 5 | Volume do buzzer, 0–100 % | 80 |
| 6 | Tempo da pergunta de queda na bengala, s | 30 |
| 7 | Flags: b0 sensor de cima ativo · b1 háptica ativa | 0x03 |

## Commands (Write com resposta)
| Opcode | Comando | Bytes seguintes |
|---|---|---|
| 0x01 | ACK de evento | seq, prazo de escalada em s (u16). Prazo 0 = sem escalada. Se o prazo passar sem `0x02`, a bengala toca a sirene sozinha |
| 0x02 | Ajuda a caminho | — (cancela o prazo de escalada) |
| 0x03 | Sirene ligada | — |
| 0x04 | Sirene desligada | — |
| 0x05 | Encontrar a bengala (apitar alguns segundos) | — |
| 0x06 | Utilizador está bem (cancela a verificação de queda) | — |
| 0x07 | Testar vibração | máscara de motores (b0 frente, b1 cima, b2 esquerda, b3 direita) |
| 0x08 | Compass Lock | 1 liga · 0 desliga |

## Sensor data (Notify)
| Bytes | Conteúdo |
|---|---|
| 0–1 | Distância à frente, mm (0xFFFF = sem eco) |
| 2–3 | Distância em cima, mm (0xFFFF = sem eco) |

Basta notificar a 2–5 Hz: a app usa estes valores para juntar a distância à descrição do ambiente
e para mostrar no ecrã; a háptica é toda local na bengala.

## Emparelhamento
Manter o botão premido 10 s com a bengala na base de carga abre uma janela de 60 s para emparelhar
(bip de confirmação). Fora dessa janela só os telemóveis já emparelhados se ligam.
