# HOST Convenção

Sistema web de credenciamento e controle de estoque de camisas, com React, Vite e Supabase.

## Acesso

O sistema não possui login, cadastro de usuários nem recuperação de senha. Qualquer pessoa com o endereço publicado pode visualizar e alterar os dados. O frontend utiliza exclusivamente a chave pública `publishable` (ou a chave legada `anon`) do Supabase.

**Importante:** isto é acesso público, não apenas ausência de uma tela de login. Qualquer visitante poderá alterar cadastros, check-ins, entregas e estoque. Não existe autenticação para identificar quem fez uma alteração. As permissões do banco não concedem `DELETE`, e a interface não oferece exclusão. Não coloque dados pessoais sensíveis no sistema.

## Configuração local

1. No Supabase, abra **Project Settings > API** e copie a **Project URL** e a chave **Publishable** (ou `anon`).
2. Copie `.env.example` para `.env` e preencha:
   ```env
   VITE_SUPABASE_URL=https://SEU-PROJETO.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=sua-chave-publishable
   ```
   A variável `VITE_SUPABASE_ANON_KEY` antiga também é aceita para compatibilidade.
3. No Supabase, abra **SQL Editor**, cole e execute todo o conteúdo de `supabase/schema.sql`.
4. Execute:
   ```bash
   npm install
   npm run dev
   ```

Não crie usuários no Supabase Authentication. Não use `service_role` ou `secret` keys no frontend, em variáveis `VITE_*`, no Git ou na Vercel.

## Publicação na Vercel

1. Importe o repositório do projeto na Vercel.
2. Em **Settings > Environment Variables**, configure:
   - `VITE_SUPABASE_URL` = URL do projeto Supabase.
   - `VITE_SUPABASE_PUBLISHABLE_KEY` = chave pública Publishable (ou `anon`).
3. Marque os ambientes necessários (Production, Preview e Development).
4. Faça um novo Deploy. Se alterar as variáveis depois, faça redeploy para reconstruir o frontend.

O projeto usa Vite; a Vercel normalmente detecta automaticamente o preset. Se precisar preencher manualmente: Framework Preset **Vite**, Build Command `npm run build`, Output Directory `dist`.

## Permissões e banco

O script mantém RLS habilitado e cria políticas para o papel `anon` e `authenticated` permitindo somente `SELECT`, `INSERT` e `UPDATE`. Não concede `DELETE` nas tabelas. As funções RPC necessárias à importação, check-in, desfazer check-in, entrega e estorno de entrega estão liberadas para `anon` e `authenticated`; as verificações de `auth.uid()` foram removidas. As funções não incluem operação de exclusão.

O script também remove as políticas antigas das tabelas do projeto para evitar que uma política autenticada anterior interfira no novo modelo. Execute-o no SQL Editor do projeto correto.

## Funcionalidades preservadas

- Cadastro e edição de colaboradores.
- Importação e exportação de Excel.
- Check-in e desfazer check-in, com horário do banco e regra de pontualidade até 09:05:59 no fuso de Fortaleza.
- Controle de estoque por operação e tamanho.
- Registro de entrega de camisa e estorno, com ajuste transacional do estoque.
- Atualização em tempo real das tabelas compartilhadas.

## Revisão de segurança e limitações

- A chave `publishable`/`anon` é pública por definição; sua proteção depende das políticas RLS e dos privilégios do banco.
- Como leitura e escrita são públicas, qualquer pessoa que obtenha o link pode inserir ou modificar dados, inclusive adulterar estoque ou informações de colaboradores. A ausência de `DELETE` não impede alterações indevidas.
- Sem autenticação, não há trilha confiável de autoria nem como restringir o acesso a convidados. Compartilhar o link equivale a conceder acesso de edição.
- As políticas públicas são aplicadas às tabelas atuais, incluindo tabelas reservadas para módulos futuros (`lunch_*`, `prizes` e `prize_draws`). Se esses módulos forem ativados, reavalie as permissões antes.
- O script não concede exclusão aos papéis `anon` e `authenticated`. Operações feitas pelo proprietário do projeto, pelo SQL Editor ou por uma chave administrativa continuam fora desse limite.
- Revise os dados importados e faça backup antes de executar alterações no banco de produção.
