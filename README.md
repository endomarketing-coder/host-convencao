# HOST Convenção — primeira versão

Sistema web responsivo para credenciamento, registro de pontualidade e controle de entrega de camisas. Construído do zero com React + Vite + Supabase.

## O que já está implementado
- Login por Supabase Auth (somente usuários autenticados acessam os dados).
- Lista geral de colaboradores, com busca por nome/operação e filtros.
- Importação da primeira aba do Excel (Nome, Operação, Tamanho). Registros com tamanho `Aguardando` ficam com status `Aguardando camisa`.
- Cadastro, edição e exclusão de colaboradores.
- Registro de chegada pelo relógio do banco de dados, no fuso `America/Fortaleza`.
- Pontualidade até 09:05:59; a partir de 09:06 é atraso.
- Exportação Excel com credenciamento e resumo por operação.
- Cadastro de estoque por operação/tamanho, entrega de camisa com baixa transacional e estorno.
- Tabelas preparadas para almoço, brindes e sorteios futuros.

## Configuração
1. Crie um projeto Supabase (ou um projeto separado para a convenção).
2. No SQL Editor, execute `supabase/schema.sql`.
3. Em Authentication > Users, crie os usuários que poderão acessar o sistema.
4. Copie `.env.example` para `.env` e preencha `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY`.
5. Execute:
   ```bash
   npm install
   npm run dev
   ```
6. Para publicar na Vercel, importe o repositório e configure as duas variáveis de ambiente.
7. Entre no sistema e importe o arquivo Excel. O importador seleciona a aba `HOST-controle-de-uniformes (5)` automaticamente.

## Observações importantes
- A importação usa o nome como identificador para atualizar registros existentes e preservar presença/entregas. Confira nomes duplicados antes de importar.
- As 3 linhas sem operação permanecem com `Operação a definir`; atribua a operação correta antes do sorteio.
- O sistema não assume que a chegada equivale à entrega da camisa: são ações separadas. Assim, uma pessoa pode estar presente e ainda retirar a camisa depois.
- O estoque começa vazio. Cadastre o saldo físico de cada operação/tamanho antes de registrar entregas.
- Os horários são armazenados como `timestamptz`; a regra de pontualidade considera o horário local de Fortaleza.
- Nesta versão, todos os usuários autenticados têm acesso de operação ao sistema. Antes do evento, definiremos quem terá perfil de administração e quem poderá apenas credenciar, se necessário.

## Critério da pontualidade
A classificação individual considera pontual quem registrar chegada até 09:05:59 (inclusive). A exportação resume cada operação usando pontuais dividido pelo total cadastrado naquela operação; quem não comparecer não pontua. Isso evita que ausências desapareçam do denominador da gincana.
