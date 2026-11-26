# Design system e sistema de cartas do WhereIsFut

**Revisão: 16/11/2026. Adaptado à arquitetura Firebase Spark.**

Este documento registra a identidade esportiva e o fluxo implementado de carta e foto de perfil. O aplicativo permanece no projeto `where-is-fut`, sem Cloud Storage, Functions ou backend externo. A carta usa o mesmo UID do cadastro e é uma apresentação dos dados do perfil; não cria uma identidade duplicada.

## 1. Identidade visual

| Token | Cor |
| --- | --- |
| Fundo | `#0B0E14` |
| Superfície | `#151A24` |
| Borda de superfície | Branco com 8% de opacidade |
| Ação principal | `#00E676` |
| Destaque ciano | `#00E5FF` |
| Destaque magenta | `#FF2A85` |

Textos e menus usam **Inter**. Números, posição e textos da carta usam **Oswald**. As fontes são embarcadas no aplicativo, com as licenças OFL em `assets/fonts`, e não exigem download em execução. Tema, formulários, botões e fundo de abertura Android seguem a paleta escura.

Implementações: [cores](../lib/core/theme/app_colors.dart) e [tema](../lib/core/theme/app_theme.dart).

## 2. Uma carta por cadastro

- Todo perfil tem uma carta associada ao seu UID, incluindo cadastros anteriores a esta revisão.
- A carta aparece em **Meus grupos → Ver minha carta** e como prévia no editor de perfil.
- Nome/apelido, posição preferida e foto acompanham o perfil. O UID não aparece na imagem exportada.
- Sem foto, usa-se uma silhueta; a foto é opcional e pode ser adicionada depois.
- Os seis atributos começam em **60**, com Overall 60 e tier Bronze em todas as posições.
- Perfis antigos sem o mapa de atributos recebem esses valores na leitura e os persistem na próxima edição.
- A carta pessoal não altera nota de habilidade, papel ou posição oficial no grupo. Os dados usados na lista de presenças continuam canônicos.

O perfil legado preserva os atributos iniciais. A carta atual deriva atributos de `playerStats.xp`, alterado somente por súmula finalizada e recibo único. O jogador não pode elevar XP diretamente, enviar um Overall oficial ou escolher um tier persistido.

## 3. Tiers visuais e composição

| Overall | Tier | Fundo | Texto |
| --- | --- | --- | --- |
| 50–64 | Bronze | `#E2B49A → #A66E4E` | `#2B180E` |
| 65–79 | Prata | `#E5E9EC → #A2ABB2` | `#1E2429` |
| 80–89 | Gold | `#F6E27A → #C99E2C` | `#2B2308` |
| 90–99 | Especial | `#15192B → #0E1324 → #1A102E` | Branco e magenta |

A foto ocupa uma área própria em **faixa diagonal**, como a faixa de uma camisa: começa na borda superior do escudo, tem a borda esquerda inclinada e a base subindo para a direita. Um filete na cor da borda do nível acompanha o corte (magenta na especial). Overall, posição e bola ficam no canto superior esquerdo, sobre o fundo da carta. A base da foto fica acima do nome, com folga para a ponta inferior. Abaixo da foto vêm o nome e os seis atributos em 3 × 2, com o rótulo acima do valor, e `WHEREISFUT` no rodapé, afastado da ponta do escudo. Sem foto, a mesma área mostra a silhueta.

Todas as cartas têm **borda dupla** e sombra suave em volta do escudo. Nas cartas base, o filete externo alterna brilho e sombra metálicos ao longo do escudo e um segundo filete, recuado e mais discreto, passa por baixo da foto. A especial mantém a borda dupla ciano `#00F5D4`/magenta `#FF2A85` e o brilho ao redor do escudo. A textura geométrica é desenhada em Flutter.

A faixa diagonal substituiu, em 25/11/2026, a foto retangular colada à borda direita, que parecia recortada pelo escudo. Conferida no app normal com Firebase local e AVD API 30 (início, Minha carta, arte de compartilhamento, pódio, perfil e boas-vindas, com texto 1.3 e sem erros no logcat) e na web (roteiro base e roteiro de súmula, foto e carta em release e em debug, sem `RenderFlex`). Evidências em `.dart_tool/verification/` com os prefixos `carta-foto-local-` e `carta-foto-web-`. A borda dupla, a folga entre foto e nome e a folha de prévia foram conferidas em 26/11/2026 em formato reduzido: suíte Flutter, início e Minha carta no Android (com texto 1.3 e logcat limpo) e, na web, os roteiros base e de foto e carta passando pela folha (prefixos `carta-borda-local-` e `carta-borda-web-`). No AVD, a câmera e o seletor de arquivos do Android não responderam, então a folha foi exercitada no Android apenas pelos testes de widget.

Proporção da carta: largura × 1,48. A tela completa adapta a largura ao espaço disponível. O desenho mantém sua escala tipográfica para não quebrar a composição; a semântica continua expondo nome, Overall, posição e atributos aos leitores de tela. Nomes com mais de 14 caracteres usam fonte menor e, se ainda não couberem, reticências.

Código: [PlayerCardWidget](../lib/core/widgets/player_card_widget.dart), com `CardThemeConfig`, recorte e pintura do escudo.

## 4. Foto do perfil e da carta no Spark

O fluxo substitui o upload para Firebase Storage da proposta inicial:

1. Abrir **Meu perfil → Adicionar/Alterar foto** e escolher **Câmera** ou **Galeria**.
2. Recortar obrigatoriamente em proporção **1:1**, com ajuste e rotação na interface nativa.
3. Normalizar para **512 × 512** e reencodar JPEG sem EXIF, inclusive localização. A compressão começa em qualidade 80 e reduz progressivamente se necessário.
4. Mostrar a folha **Assim ficará sua carta**, com a foto já na carta: **Usar esta foto** aplica a prévia ao formulário, **Escolher outra** reabre Câmera/Galeria e **Cancelar** mantém a foto anterior. A foto recuperada após o Android encerrar o app passa pela mesma folha.
5. Exibir a prévia no avatar e na carta. Cancelar o seletor/recorte preserva a foto anterior; sair do formulário não confirma a alteração.
6. Ao tocar **Salvar perfil**, gravar perfil, nomes compartilhados e a foto na mesma transação. Remover foto também depende desse salvamento.

Apenas uma imagem compacta, de no máximo **65.536 bytes (64 KiB)**, fica em `users/{uid}/media/avatar` como Blob. Ela não fica embutida no documento principal e o campo binário não é indexado. Não há URL pública, Firebase Storage ou imagem duplicada em cada grupo.

Somente o titular pode ler, substituir e remover a imagem. Integrantes do mesmo grupo não recebem acesso automático à foto privada. Compartilhar a carta é uma escolha explícita do titular.

As regras verificam proprietário, campos permitidos, assinatura inicial JPEG, MIME, dimensões declaradas, tamanho máximo e timestamp do servidor. O cliente verifica as dimensões do arquivo codificado antes de renderizar; uma imagem inválida mostra a silhueta. Regras não decodificam pixels.

Essa solução é específica para avatares pequenos no MVP: usa a cota de armazenamento/tráfego do Firestore Spark. Não deve ser expandida para fotos originais, álbuns ou vídeos. Uma mudança futura de escala exigirá reavaliar armazenamento.

### Interrupção pelo Android

Antes do seletor, salva-se um contexto pendente com UID e projeto no diretório privado do app. Na retomada, os mecanismos de recuperação dos plugins são consultados. A foto só é apresentada para revisão se conta e ambiente ainda forem os mesmos; não é salva automaticamente. O contexto é removido ao concluir/cancelar. Fotos de outra conta não são reaproveitadas.

Código: [seletor e processamento](../lib/features/auth/data/avatar_picker.dart), [persistência](../lib/features/auth/data/firebase_profile_repository.dart) e [editor](../lib/features/auth/presentation/profile_screen.dart).

## 5. Atributos e Overall

| Sigla | Atributo |
| --- | --- |
| RIT | Ritmo/reflexo |
| FIN | Finalização |
| PAS | Passe/visão |
| DRI | Drible/destaque |
| DEF | Defesa/solidez |
| FIS | Físico/resistência |

Os valores válidos vão de 50 a 99. As posições do projeto são normalizadas: `pivo → PIV`, `ala → ALA`, `fixo → FIX` e `goleiro → GOL`.

Pesos percentuais, na ordem RIT/FIN/PAS/DRI/DEF/FIS:

| Posição | RIT | FIN | PAS | DRI | DEF | FIS |
| --- | --- | --- | --- | --- | --- | --- |
| PIV | 20 | 30 | 15 | 25 | 5 | 5 |
| ALA | 25 | 15 | 25 | 25 | 5 | 5 |
| FIX | 10 | 5 | 20 | 5 | 35 | 25 |
| GOL | 10 | 2 | 15 | 3 | 50 | 20 |

Overall é a média ponderada, arredondada e limitada a 50–99. O tier é derivado desse valor e não é armazenado separadamente. Campos persistidos inválidos são rejeitados pelo modelo.

### Evolução por súmula finalizada

A progressão oficial usa `MatchEvolutionEngine` e `PlayerCareer`, com regras distintas para linha/goleiro, até 4 XP por atributo por partida (com rodízio, +1 a cada 2 quedas jogadas, até 8; veja [súmula](sumula_partida.md#evolução-diferenciada)) e custo crescente conforme o valor do atributo: 4 XP em 50–64, 8 em 65–79, 16 em 80–89 e 32 em 90–98. O teto é 99. O XP excedente passa para o próximo ponto.

O valor inicial 60 corresponde a 40 XP acumulados. Os atributos e o progresso são derivados do XP canônico. Todo encerramento soma partidas, gols, assistências, defesas e vitórias, independentemente da duração. Somente a concessão de XP exige dez minutos ou mais; repetir o processamento não duplica estatísticas nem evolução. A tela da carta exibe o progresso de cada atributo.

A tabela completa de eventos, os recibos e o fluxo implementado estão na [especificação da súmula e sorteio](sumula_partida.md). A antiga função experimental `PlayerAttributes.evolve` foi substituída por esse motor único. O ranking por grupo exibe o Top 3 em cartas no pódio de **Maior Overall**, **Artilheiro**, **Garçom** e **Paredão**.

Código: [atributos](../lib/features/cards/domain/player_attributes.dart), [carreira](../lib/features/cards/domain/player_career.dart) e [evolução](../lib/features/matches/domain/match_evolution_engine.dart).

## 6. Compartilhar a carta

**Minha carta → Compartilhar carta** captura somente o desenho em PNG, com a foto e os dados exibidos. O aplicativo abre a folha nativa de compartilhamento; o usuário escolhe o destino, como WhatsApp. Não há envio automático nem necessidade de instalar WhatsApp para visualizar a carta.

A captura aguarda a renderização e o carregamento da imagem. O arquivo é entregue pelo `share_plus`, usando cache temporário do sistema. A exportação não inclui e-mail, UID, convites, tokens ou outras informações privadas do perfil. Uma cópia compartilhada fora do aplicativo não é removida quando a foto do perfil é apagada.

Código: [tela da carta](../lib/features/cards/presentation/my_card_screen.dart) e [exportação](../lib/features/cards/data/card_exporter.dart).

## 7. Dependências e validação

Versões efetivas em [pubspec.yaml](../pubspec.yaml): `image_picker`, `image_cropper`, `flutter_image_compress`, `path_provider` e `share_plus`. O recorte Android usa atividade não exportada. Não são necessários `firebase_storage`, `cached_network_image`, `google_fonts` nem `screenshot` para este fluxo.

Testes de regras cobrem isolamento das fotos, tamanho/formato, atomicidade e bloqueio de atributos forjados, além dos fluxos anteriores. Testes Flutter cobrem tiers, pesos, nomes longos, foto como prévia, cancelamento, remoção e recuperação. A validação Android verifica compressão nativa, persistência da foto e captura PNG, preservando os testes de grupos, convite e concorrência de vagas.

Em 16/11/2026, passaram análise estática, 41 testes Flutter e 41 testes de regras. A cobertura das cartas inclui curva de XP, teto por partida, aplicação única e privacidade dos recibos. A integração anterior de foto/carta passou no Android API 30. Galeria, recorte nativo, salvamento e seletor de compartilhamento foram conferidos separadamente com imagem fictícia e sem envio. A câmera física não foi validada no AVD sem câmera. No Firebase online Spark, passaram perfil/foto atômicos, súmula e aplicação idempotente dos resultados; os bloqueios de perfil e XP foram confirmados e as contas temporárias removidas.
