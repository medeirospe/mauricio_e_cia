# Maurício & Cia · Mapa do projeto

Esta pasta reúne a aplicação estática adaptada do Vans Studio Hair. Abra [dist/index.html](dist/index.html) para testar a cópia. Os arquivos em `dist/` são o próprio código-fonte e dispensam compilação. A pasta pode ser transferida inteira para outro repositório.

## Acesso e dados

A cópia abre em **demonstração local**. Use os perfis de cliente e de administração para acompanhar a mesma reserva nos dois lados. O navegador guarda o papel na aba (`sessionStorage`) e os dados de teste no dispositivo (`IndexedDB`, base `mauricio-e-cia-demo`). As reservas ficam apenas na demonstração. Equipe, catálogo, preços, durações e atendimentos são exemplos.

O projeto original usa Supabase por padrão e ativa a demonstração com `?demo=1`. Para o Maurício & Cia, o banco próprio e a publicação ficam para a próxima etapa. Em produção, o fluxo previsto usa e-mail e senha, cadastro de cliente, confirmação por e-mail quando exigida e verificação do acesso administrativo pelo servidor.

## Telas e navegação

O trecho da URL após `#` seleciona a tela. As abas internas pertencem à tela atual.

| Rota | Função |
| --- | --- |
| `#home` | Apresenta cabelo, barbearia e unhas, destaques, avaliações e acesso ao agendamento. |
| `#services` | Busca e filtro por categoria. O botão de agendamento leva o serviço escolhido para a reserva. |
| `#gallery` | Mostra inspirações ilustrativas até que haja um álbum com fotos. A partir daí, exibe os álbuns com conteúdo. |
| `#about` | Apresenta o salão e dá acesso ao agendamento. |
| `#contact` | Rola a página inicial até endereço, horários, mapa e canais de contato. |
| `#booking` | Área do cliente com novo agendamento, próximos horários, histórico, cancelamento e edição do perfil. |
| `#admin` | Painel com dashboard, agenda, serviços, galeria e equipe. |

O **dashboard** filtra os atendimentos por período, profissional, serviço e busca. O filtro de status refina o histórico. Os valores são estimativas com base nos agendamentos. Concluídos entram na receita, pendentes e confirmados entram na previsão. Cancelados ficam fora dos valores.

Na **agenda**, a equipe alterna entre dia, semana e mês, consulta vagas e gerencia cada atendimento. Uma reserva manual já entra confirmada e pode ser vinculada a uma conta por e-mail. O painel prepara uma mensagem para copiar e enviar manualmente pelo WhatsApp.

Em **Serviços**, cadastre nome, categoria, preço, duração e disponibilidade. Em **Equipe**, ative profissionais e vincule os serviços que cada um atende. Sem alguém habilitado e ativo, o serviço fica indisponível para agendamento. Em **Galeria**, crie álbuns, envie fotos, escolha a capa ou remova imagens.

## Como funciona uma visita

1. O cliente escolhe um ou mais serviços na ordem desejada e seleciona um profissional habilitado para cada um.
2. Serviços consecutivos da mesma pessoa formam uma etapa. Ao trocar de profissional, o início da próxima etapa avança até o próximo múltiplo de 15 minutos, se necessário.
3. O calendário oferece horários futuros de hoje até 30 dias à frente, no fuso `America/Sao_Paulo`. A visita inteira precisa caber em um período contínuo de expediente. A agenda verifica conflitos do cliente e de cada profissional.
4. O cliente revisa preço, duração, sequência e observações. O envio revalida o catálogo e a disponibilidade. Cada etapa fica pendente até a equipe confirmar.
5. O salão pode confirmar antes do início e concluir a partir do início. O cliente pode cancelar um horário próprio pendente ou confirmado enquanto for futuro, informando o motivo. Em uma visita com várias etapas, as demais reservas são mantidas.

**Expediente padrão** de terça a sexta das 10h às 19h e sábado das 8h às 18h. Domingo e segunda ficam fechados. Uma exceção por data substitui a semana e as pausas diárias, inclusive em feriados. Sem exceção, os feriados previstos em `schedule.js` ficam fechados. Alterar o expediente afeta toda a equipe e preserva as reservas existentes.

## Onde alterar

| Arquivo em `dist/` | Responsabilidade |
| --- | --- |
| `index.html` | Estrutura das telas, formulários, menus, diálogos e carregamento dos scripts. |
| `styles.css`, `identidade.css`, `schedule.css` | Componentes, cores e painéis, identidade do cabeçalho e da página inicial, editor de horários. |
| `assets/`, `logo-mauricio.svg` | Fontes com as respectivas licenças, fotos locais e símbolo vetorial baseado na referência do salão. |
| `app.js` | Navegação, contato, estado, catálogo, acesso, reservas, gestão e sincronização. |
| `schedule.js`, `schedule-editor.js` | Cálculo de períodos, feriados, pausas, exceções e edição do expediente. |
| `demo.js` | Dados de teste e operações locais que simulam o servidor. |
| `studio-db.js` | Adaptador do Supabase, conversão de horários, leitura e gravação dos dados. |

As telas visíveis de agenda, dashboard e horários do cliente consultam as reservas a cada 10 segundos. A seleção de horários verifica ocupação a cada 30 segundos quando há uma data escolhida. A janela também atualiza os dados ao recuperar o foco.

## Contrato para o futuro Supabase

O projeto estático de origem não inclui as migrações SQL. Depois de implementar o contrato abaixo em um projeto próprio, carregue o SDK do Supabase antes de `studio-db.js` em `index.html`. Preencha `studioConnection.url` e `studioConnection.publishableKey` em `studio-db.js` com os dados públicos do novo projeto. A opção `?demo=1` continuará disponível para testes locais.

| Área | Tabelas e operações esperadas |
| --- | --- |
| Contas | Supabase Auth, `perfis` associado ao ID de autenticação, funções `eh_administrador` e `buscar_cliente_por_email`. |
| Catálogo | `servicos` com preço em centavos e duração em minutos. `profissionais.servicos_habilitados` guarda os IDs dos serviços atendidos. Sem essa coluna, o adaptador legado limita a visita a um profissional. |
| Expediente | `horarios_estudio` com `id = 1`, `regras` e `revisao`. A gravação compara a revisão para evitar sobrescrever outra edição. |
| Reservas | `agendamentos` guarda início, fim, cliente, profissional, situação, total, observações, dados de cancelamento, `visita_id` e `visita_ordem`. `agendamento_servicos` preserva a ordem e o nome de cada item. |
| Operações de agenda | `horarios_ocupados`, `criar_visita`, `criar_agendamento`, `editar_agendamento`, `alterar_situacao_agendamento` e `cancelar_agendamento`. |
| Fotos | `albuns`, `album_de_fotos`, função `atualizar_fotos_album` e bucket `galeria-estudio`. Cada imagem usa um caminho próprio dentro da pasta do álbum. |

Na integração, aplicar políticas de acesso por usuário e papel. O catálogo público precisa expor apenas os cadastros ativos. A consulta de ocupação deve retornar somente os intervalos reservados. O servidor precisa validar permissões, preços, durações, habilitações e conflitos, além de gravar todas as etapas de uma visita em uma única transação, sem duplicá-las em caso de reenvio.
