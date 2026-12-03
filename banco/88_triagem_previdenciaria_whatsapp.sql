-- 88_triagem_previdenciaria_whatsapp.sql — a ficha da triagem previdenciária do WhatsApp
--
-- Pedido do Breno (08/11/2026, retomado em 03/12/2026): a assistente do WhatsApp só sabia
-- triar servidor público. Quem chegasse falando de BPC/LOAS, auxílio por incapacidade,
-- aposentadoria, salário-maternidade ou pensão caía em "Outra área" e chegava cru.
--
-- A assistente ganhou uma trilha previdenciária (funcoes/whatsapp-bot.ts). As respostas
-- continuam indo para `ficha.respostas` (JSONB, sem coluna nova); o que muda é o modelo:
-- a ficha nasce com o de PAD, porque no primeiro "oi" ainda não se sabe a área, e a
-- assistente troca para este modelo quando registra area = "Previdenciário". Sem ele,
-- a tela de fichas abriria uma triagem de INSS com as seções de portaria e citação.
--
-- Rodar no SQL Editor do Supabase ANTES de implantar a função nova. Pode rodar de novo:
-- só insere se o modelo ainda não existir.

insert into public.ficha_modelo (escritorio_id, nome, area, ordem, estrutura)
select e.id, 'Triagem WhatsApp — Previdenciário', 'Previdenciário', 21, $json$
[
 {"s":"Triagem feita pela assistente do WhatsApp","c":[
  {"k":"z_nota","r":"Preenchida automaticamente a partir da conversa. Confira as datas antes de concluir qualquer coisa: o cliente pode ter informado de memória.","t":"info"},
  {"k":"urgencia","r":"Classificação de urgência (calculada pelo sistema)","t":"esc","op":["normal","alta","urgente"]},
  {"k":"urgencia_motivo","r":"Por que","t":"long"},
  {"k":"alertas_internos","r":"Indicativos para conferir (recurso ao CRPS, prescrição, qualidade de segurado, prazo da pensão)","t":"long"}]},
 {"s":"1. Quem é","c":[
  {"k":"nome","r":"Nome","t":"txt"},
  {"k":"fone","r":"WhatsApp","t":"txt"},
  {"k":"cidade","r":"Cidade","t":"txt"},
  {"k":"uf","r":"UF","t":"txt"},
  {"k":"consentimento","r":"Consentiu com o uso dos dados (LGPD)?","t":"sn"},
  {"k":"area_triagem","r":"Área","t":"esc","op":["Previdenciário","Servidor público","Outra área"]},
  {"k":"papel","r":"Quem está falando","t":"esc","op":["O próprio segurado","Familiar ou responsável pelo segurado","Outro"]}]},
 {"s":"2. Benefício e situação no INSS","c":[
  {"k":"assunto","r":"Benefício","t":"esc","op":["BPC/LOAS","Auxílio por incapacidade","Aposentadoria","Salário-maternidade","Pensão por morte","Outro benefício do INSS"]},
  {"k":"situacao_inss","r":"Situação no INSS","t":"esc","op":["Ainda não pediu","Pedido em análise","Negado","Benefício cortado (cessado)","Recebe, mas acha que está errado","Já tem ação na Justiça"]},
  {"k":"acusacao","r":"Relato da pessoa (o que pediu, o que aconteceu)","t":"long"},
  {"k":"vinculo_inss","r":"Ligação com o INSS","t":"esc","op":["Carteira assinada","Contribuinte individual / MEI","Trabalhador rural / pescador","Desempregado(a)","Nunca contribuiu","Não sabe"]},
  {"k":"tem_advogado","r":"Já tem advogado no caso?","t":"sn"},
  {"k":"documentos","r":"Documentos que diz ter / enviou","t":"long"}]},
 {"s":"3. Conforme o benefício","c":[
  {"k":"bpc_tipo","r":"BPC: pessoa com deficiência ou idoso","t":"esc","op":["Pessoa com deficiência","Idoso (65 anos ou mais)"]},
  {"k":"grupo_familiar","r":"BPC: quem mora na casa e a renda somada","t":"long"},
  {"k":"cadunico","r":"BPC: CadÚnico","t":"esc","op":["Sim, atualizado","Sim, desatualizado","Não","Não sabe"]},
  {"k":"problema_saude","r":"Problema de saúde (nas palavras da pessoa)","t":"long"},
  {"k":"idade","r":"Idade","t":"txt"},
  {"k":"atividade_especial","r":"Trabalhou exposto a ruído, calor, produto químico ou agente biológico?","t":"esc","op":["sim","não","não sei"]},
  {"k":"trabalho_rural","r":"Trabalhou na roça / pesca?","t":"sn"},
  {"k":"relacao_falecido","r":"Pensão: relação com quem faleceu","t":"esc","op":["Cônjuge ou companheiro(a)","Filho(a)","Pai ou mãe","Outro"]}]},
 {"s":"4. Datas","c":[
  {"k":"data_requerimento","r":"Data do pedido no INSS (DER)","t":"data"},
  {"k":"data_ciencia_negativa","r":"Quando soube da negativa ou do corte","t":"data"},
  {"k":"data_pericia","r":"Perícia marcada","t":"data"},
  {"k":"data_ultima_contribuicao","r":"Última contribuição / último emprego","t":"data"},
  {"k":"data_parto","r":"Parto (salário-maternidade)","t":"data"},
  {"k":"data_obito","r":"Óbito (pensão)","t":"data"},
  {"k":"datas_aproximadas","r":"Alguma data foi dada de forma aproximada?","t":"long"}]},
 {"s":"5. Encaminhamento","c":[
  {"k":"formato","r":"Formato preferido","t":"esc","op":["Presencial","Online"]},
  {"k":"encaminhamento","r":"O que a assistente fez","t":"esc","op":["Agendou automaticamente","Só triagem — aguardando o Dr. Breno","Urgente — Dr. Breno avisado","Encaminhado a atendimento humano","Outra área / fora do perfil"]},
  {"k":"resumo","r":"Resumo da assistente","t":"long"}]}
]
$json$::jsonb
from public.escritorio e
where not exists (
  select 1 from public.ficha_modelo m
  where m.escritorio_id = e.id and m.nome = 'Triagem WhatsApp — Previdenciário');

-- Conferência: o modelo novo aparece ao lado do de PAD, com 6 seções (aplicado em 03/12/2026).
select nome, area, ativo, jsonb_array_length(estrutura) as secoes
  from public.ficha_modelo where nome like 'Triagem WhatsApp%' order by ordem;
