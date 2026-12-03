# banco/bot-whatsapp — as migrações da assistente do WhatsApp

Estes três arquivos nasceram numa pasta de trabalho à parte (`bot-whatsapp/`, fora do Git) e
foram aplicados no Supabase em setembro, outubro e novembro de 2026. Vieram para cá em
03/12/2026 para o repositório ter o banco inteiro. **Não rode de novo**: já estão aplicados, e o
efeito deles está no `estrutura-atual.sql`.

Os números (26, 27, 29) são da numeração da pasta do bot e repetem números de `banco/`
(`26_familia`, por exemplo) — por isso ficam nesta subpasta, com o nome original, que é como
os commits e as anotações se referem a eles.

- `26_whatsapp_bot.sql` — conversas, mensagens, modelo de ficha da triagem de PAD, origens.
- `27_medicao_clique.sql` — medição do clique do anúncio (`bot_clique`, `bot_conversao`, `gclid`).
- `29_vigia_lead_parado.sql` — o vigia que avisa por e-mail quando um lead fica sem resposta.
