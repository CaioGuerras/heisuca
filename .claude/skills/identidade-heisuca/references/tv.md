# TV: onde está cada coisa e as regras

Conferido no ramo de produção `claude/producao-3034` em 28/11/2026. Caminhos relativos à raiz do repositório. Se o código mudou, o código vale.

## App Flutter na TV (Android TV, Google TV, Fire TV)

**Detecção.** `PlatformDetector.isTV()` (`apps/app/lib/utils/platform_detector.dart`). A pessoa pode forçar o modo TV;
o valor muda na hora. Não detecte TV por tamanho de tela.

**Telas próprias** em `apps/app/lib/heisuca/tv/`: início (`heisuca_tv_home_screen.dart`), título
(`heisuca_tv_title_screen.dart`), configurações, menu, cabeçalho, fundo (`heisuca_tv_canvas.dart`) e o aquecimento
do player (`heisuca_tv_playback_warmup.dart`).

**Voltar** (`heisuca_tv_back_handler.dart`, `HeisucaTvBackHandler`):
- no Início, fora do destaque, o 1º Voltar leva o foco ao destaque;
- no destaque, Voltar sai do app no Google TV e Android TV e pede uma confirmação curta na Fire TV;
- em qualquer outra tela, volta um nível;
- nunca sair do app sem querer. Tela nova não trata Voltar por conta própria: passa por esse gerenciador ou pela pilha
  de rotas.

**Foco** (`apps/app/lib/focus/`): use o que existe antes de escrever outro.

| Precisa de | Use |
| --- | --- |
| Tecla do D-pad, OK, Voltar, menu | `key_event_utils.dart` (`dpadKeyHandler`: OK age uma vez, sem repetir) e `dpad_navigator.dart` |
| Repetição ao segurar a seta | `key_repeat_helper.dart` |
| Restaurar o foco ao voltar | `focus_memory_tracker.dart` (`FocusMemoryTracker`) |
| Fileiras do início (subir e descer entre elas) | `hub_vertical_navigation.dart` |
| Tela coberta por outra não roubar o foco | `covered_route_focus_boundary.dart` |
| Botão, chip, campo, slider, barra de ações focáveis | `focusable_*.dart` |
| Borda do foco no pôster | `card_focus_scope.dart` e `focus_chrome.dart` |
| Mostrar foco só em navegação por tecla | `input_mode_tracker.dart` |
| Teclas de mídia do controle (play, pausa) | `transport_keys.dart` |
| Medidas do foco | `focus_theme.dart` (`FocusTheme`; ver tokens.md, seção 6) |

**Cor e tipo.** Só os temas escuros Shikkoku e Sumi (`CgflixPalette.tv` = Shikkoku; tokens.md, seção 1). Texto ≥ `tvTexto` (24),
título `tvTitulo` (48), margem segura `espacoTvMargem` (48) nos quatro lados.

## TV Samsung e LG (app web com Enact)

O app de TV web não está no ramo do app Flutter; confira o ramo da TV antes de mexer. Regras que valem lá:
- **Spotlight** é o único gerenciador de foco: contêiner com `SpotlightContainerDecorator`, `enterTo: 'last-focused'`
  para voltar ao último item, `defaultElement` para o foco inicial e `restrict` onde o foco não pode escapar.
- Listas e grades longas com `VirtualGridList`/`VirtualList` do sandstone, nunca centenas de itens montados.
- **Reserva de motor:** o navegador da TV é mais antigo e tem pouca memória. Sem recurso de CSS recente sem conferir
  suporte no motor da TV; sem `backdrop-filter`, sem filtro, sem sombra grande em muitos itens, sem animação contínua.
- Só temas escuros.

## Regras de TV (as duas implementações)

1. Tudo por D-pad, OK e Voltar. **Nada depende de hover** nem de toque longo como única forma.
2. Toda tela define o foco inicial e **restaura** o foco ao voltar para ela.
3. Todo item que age tem foco visível na hora (sem transição de entrada do anel).
4. Um gerenciador de foco só (o do framework e os utilitários acima). Nunca um segundo por cima.
5. Fileira e grade longas são virtualizadas.
6. O comando age na hora: apertar a seta durante uma animação move o foco, não espera.
7. Efeito estático: sem blur, sem filtro, sem paralaxe, sem animação contínua no fundo, sem escalonamento de itens.
   O que se mexe é o foco (escala e borda) e a troca de tela.
8. Texto de 24 ou mais, a 3 m de distância; nada fora da margem de 48.
9. Teste com o controle (ou as setas do teclado), não com o mouse.
