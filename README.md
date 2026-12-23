# Maurício & Cia · Hair Style

Salão em Itaquera, São Paulo. O site reúne cabelo, barbearia e unhas, com uma agenda compartilhada entre a área do cliente e o painel da equipe.

[Prévia no computador](docs/inicio.png) · [Prévia no celular](docs/celular.png) · [Mapa do projeto](MAPEAMENTO.md) · [Imagens e prompts](docs/imagens.md)

![Página inicial com os acessos para cabelo, barbearia e unhas](docs/inicio.png)

## Como testar

Abra [dist/index.html](dist/index.html) no navegador. O site funciona sem instalar dependências. A demonstração usa dados fictícios no navegador e dispensa senha. O mapa e os links de contato usam serviços externos.

1. Selecione uma especialidade na capa e clique em **Agendar** no serviço desejado.
2. Combine serviços, escolha um profissional por serviço e selecione um horário que comporte toda a visita.
3. Após confirmar, use **Painel** na barra de demonstração para consultar a reserva na agenda da equipe. Volte a **Cliente** para conferir o status em **Meus horários**.

A barra de demonstração fica no fim das páginas públicas e no topo das áreas internas. **Reiniciar** restaura os exemplos, apagando as alterações locais da demonstração, inclusive fotos adicionadas.

## Próxima etapa

Transfira a pasta inteira para o novo repositório. Os arquivos de execução estão em `dist/`. O [mapa técnico](MAPEAMENTO.md) descreve telas, regras e a integração futura com um Supabase próprio.

Antes da publicação, confirme com o salão os serviços, valores, durações, profissionais, horários de feriados e fotos. A nota e a contagem de avaliações são as da referência fornecida e não se atualizam automaticamente.
