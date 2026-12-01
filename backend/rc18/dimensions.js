// Copyright 2026 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

'use strict';

/**
 * Catálogo das 12 dimensões de qualidade da informação da
 * Resolução Conjunta nº 18, de 28 de novembro de 2025 (art. 2º, § 2º, incisos I a XII).
 *
 * - `definicao` é transcrição literal do normativo. Não parafrasear. Ela, `inciso` e
 *   `NORMA.dispositivoDimensoes` ficam na resposta da API e no arquivo de evidências; a tela do
 *   painel não as exibe.
 * - `categoria` separa controles sobre os dados ('dados') de prontidão/documentação no catálogo
 *   ('governanca') para evitar equiparar ausência de metadado a violação de qualidade de dados.
 * - `coleta` descreve o que ESTA versão do painel consegue observar por API:
 *     'automatica'   -> indicador calculado a partir de regras de qualidade (Dataplex DataScans);
 *     'parcial'      -> indicador técnico que cobre apenas parte da definição (metadados do
 *                       BigQuery, Data Lineage API ou aspectos do Knowledge Catalog);
 *     'declaratoria' -> sem coletor próprio: o indicador vem das regras de DataScan que a
 *                       instituição marcar com a dimensão personalizada correspondente.
 * - `dqDimensions` são os nomes de dimensão do Dataplex DataScan agregados em cada dimensão.
 */

const NORMA = Object.freeze({
  nome: 'Resolução Conjunta nº 18, de 28 de novembro de 2025',
  emissores: 'Banco Central do Brasil e Conselho Monetário Nacional',
  ementa:
    'Dispõe sobre a política de qualidade das informações prestadas na esfera de atuação do Banco Central do Brasil pelas instituições financeiras e demais instituições autorizadas a funcionar pelo Banco Central do Brasil.',
  dispositivoDimensoes: 'art. 2º, § 2º, incisos I a XII',
  vigencia: '2026-01-01',
  prazoAdequacao: '2026-12-31',
  url: 'https://www.bcb.gov.br/estabilidadefinanceira/exibenormativo?tipo=Resolu%C3%A7%C3%A3o%20Conjunta&numero=18',
  aviso:
    'Os indicadores deste painel são evidências técnicas de apoio à política de qualidade das informações da instituição. A Resolução não define métricas nem níveis mínimos por dimensão (o Banco Central do Brasil pode estabelecê-los). O painel não atesta conformidade regulatória.',
});

const DIMENSIONS = Object.freeze([
  {
    id: 'acessibilidade',
    inciso: 'I',
    nome: 'Acessibilidade',
    categoria: 'governanca',
    definicao:
      'condições que permitam aos usuários obter informações, incluindo a indicação clara do local de disponibilização, a forma de realizar eventual demanda, os prazos e outras características relevantes de acesso, assegurado tratamento especial às pessoas com deficiência',
    coleta: 'parcial',
    dqDimensions: ['ACESSIBILIDADE'],
    fontes: ['Knowledge Catalog (aspecto contacts)'],
    comoEMedido:
      'Percentual de tabelas do escopo com contatos registrados no Knowledge Catalog (aspecto contacts).',
    lacuna:
      'Cobre apenas a indicação, no catálogo de dados, de a quem dirigir demandas sobre a informação. O local de disponibilização ao usuário, os prazos e o tratamento especial às pessoas com deficiência precisam ser evidenciados pela instituição.',
    medicao: [
      {
        recurso: 'Fórmula (Knowledge Catalog — aspecto contacts)',
        acao: '(Tabelas com ao menos um contato com nome ou identificador em identities ÷ tabelas consultadas no catálogo) × 100, lido em entries.get (view=ALL).',
      },
      {
        recurso: 'Ausências e erros',
        acao: 'Tabela sem entrada no catálogo (404) conta no denominador como sem contatos. Tabelas cuja leitura falhou ficam fora do cálculo e aparecem como não verificadas.',
      },
    ],
  },
  {
    id: 'acuracia',
    inciso: 'II',
    nome: 'Acurácia',
    categoria: 'dados',
    definicao:
      'medida em que a informação fornecida reflete a realidade de maneira precisa e confiável, de acordo com a metodologia utilizada',
    coleta: 'automatica',
    dqDimensions: ['ACCURACY', 'VALIDITY', 'ACURACIA'],
    fontes: ['Dataplex DataScan (qualidade de dados)'],
    comoEMedido:
      'Percentual de regras de qualidade aprovadas na última execução dos DataScans (dimensões ACCURACY e VALIDITY).',
    lacuna:
      'Regras de validação são aproximações: a aderência à realidade também exige reconciliação com os sistemas internos.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, somando as dimensões ACCURACY, VALIDITY e ACURACIA.',
      },
      {
        recurso: 'Regras incluídas e excluídas',
        acao: 'Cada regra executada tem peso igual (critério do Dataplex). Regras suspensas, regras sem execução e scans duplicados ignorados ficam fora do cálculo.',
      },
    ],
  },
  {
    id: 'adaptabilidade',
    inciso: 'III',
    nome: 'Adaptabilidade',
    categoria: 'dados',
    definicao:
      'capacidade de gerar informações em formato que atenda às diversas demandas por informações, incluindo as não periodicamente reportadas, bem como as decorrentes de mudanças regulamentares previstas, inclusive em situações adversas ou de crise',
    coleta: 'declaratoria',
    dqDimensions: ['ADAPTABILIDADE'],
    fontes: [],
    comoEMedido: null,
    lacuna:
      'Não há regras marcadas com a dimensão ADAPTABILIDADE no escopo. É um atributo de arquitetura e de processo: o painel só mostra o resultado dos testes de geração fora da rotina que a instituição registrar.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans — dimensão personalizada)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, filtrando regras com dimension = ADAPTABILIDADE.',
      },
      {
        recurso: 'Sem fonte automática',
        acao: 'O painel lê apenas o resultado das regras cadastradas pela instituição (por exemplo, asserções SQL sobre tabelas de controle). Regras suspensas ou sem execução ficam fora; sem regras executadas, nenhum percentual é calculado.',
      },
    ],
  },
  {
    id: 'clareza',
    inciso: 'IV',
    nome: 'Clareza',
    categoria: 'governanca',
    definicao:
      'apresentação das informações de forma concisa, permitindo a fácil compreensão e atendendo às necessidades do usuário',
    coleta: 'parcial',
    dqDimensions: ['CLAREZA'],
    fontes: ['BigQuery (metadados de tabelas e colunas)', 'Knowledge Catalog (aspecto overview)'],
    comoEMedido: 'Percentual de colunas com descrição nas tabelas do escopo.',
    lacuna:
      'Cobre apenas a documentação técnica (dicionário de dados). A clareza da informação entregue ao usuário não é avaliada.',
    medicao: [
      {
        recurso: 'Fórmula (BigQuery — metadados de schema)',
        acao: '(Colunas com description preenchida ÷ total de colunas) × 100, somando todas as tabelas do escopo com metadados lidos (tables.get), incluindo campos aninhados.',
      },
      {
        recurso: 'Evidências complementares e exclusões',
        acao: 'Tabelas com descrição e tabelas com o aspecto overview no Knowledge Catalog aparecem apenas nas evidências (fora do percentual). Tabelas sem leitura de metadados ficam fora do cálculo e aparecem como não verificadas.',
      },
    ],
  },
  {
    id: 'comparabilidade',
    inciso: 'V',
    nome: 'Comparabilidade',
    categoria: 'dados',
    definicao:
      'capacidade de possibilitar ao usuário identificar e compreender semelhanças e diferenças entre informações, seja em diferentes períodos ou entre diferentes áreas geográficas ou domínios não geográficos',
    coleta: 'parcial',
    dqDimensions: ['COMPARABILIDADE'],
    fontes: ['Knowledge Catalog (termos de glossário vinculados)'],
    comoEMedido:
      'Percentual de tabelas do escopo com termo de glossário vinculado à tabela ou a uma de suas colunas (Knowledge Catalog).',
    lacuna:
      'A definição padronizada ajuda a comparar informações, mas não comprova que valores de períodos, regiões ou domínios diferentes são comparáveis: isso depende de regras de padronização marcadas com a dimensão COMPARABILIDADE.',
    medicao: [
      {
        recurso: 'Regras de qualidade (Dataplex DataScans)',
        acao: 'Quando há regras executadas com dimension = COMPARABILIDADE, o indicador principal é (regras ativas aprovadas ÷ executadas) × 100 na última execução do scan ativo de cada tabela (regras suspensas e sem execução ficam fora).',
      },
      {
        recurso: 'Glossário (Knowledge Catalog — lookupEntryLinks)',
        acao: '(Tabelas com ao menos um vínculo do tipo definition a um termo de glossário ÷ tabelas consultadas no catálogo) × 100, lendo até 50 vínculos por tabela (na tabela ou nas colunas). Tabela sem entrada (404) conta como sem vínculos; não lidas ficam fora do cálculo.',
      },
    ],
  },
  {
    id: 'completude',
    inciso: 'VI',
    nome: 'Completude',
    categoria: 'dados',
    definicao: 'capacidade de a informação atender integralmente os aspectos requeridos, com dados completos',
    coleta: 'automatica',
    dqDimensions: ['COMPLETENESS', 'VOLUME', 'COMPLETUDE'],
    fontes: ['Dataplex DataScan (qualidade de dados)'],
    comoEMedido:
      'Percentual de regras de qualidade aprovadas na última execução dos DataScans (dimensões COMPLETENESS e VOLUME).',
    lacuna:
      'Mede apenas os campos e as tabelas com regras configuradas; não verifica se todos os aspectos requeridos pelo demandante foram atendidos.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, somando as dimensões COMPLETENESS, VOLUME e COMPLETUDE.',
      },
      {
        recurso: 'Regras incluídas e excluídas',
        acao: 'Cada regra executada tem peso igual (critério do Dataplex). Regras suspensas, regras sem execução e scans duplicados ignorados ficam fora do cálculo.',
      },
    ],
  },
  {
    id: 'confiabilidade',
    inciso: 'VII',
    nome: 'Confiabilidade',
    categoria: 'dados',
    definicao: 'ausência de desvio relevante nos dados revisados em relação ao seu valor inicial',
    coleta: 'declaratoria',
    dqDimensions: ['CONFIABILIDADE'],
    fontes: [],
    comoEMedido: null,
    lacuna:
      'Não há regras marcadas com a dimensão CONFIABILIDADE no escopo. A definição trata de revisões: exige comparar o dado revisado com o valor inicialmente prestado.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans — dimensão personalizada)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, filtrando regras com dimension = CONFIABILIDADE.',
      },
      {
        recurso: 'Sem fonte automática',
        acao: 'O painel lê apenas o resultado das regras cadastradas pela instituição (por exemplo, comparações contra um snapshot da versão informada). Regras suspensas ou sem execução ficam fora; sem regras executadas, nenhum percentual é calculado.',
      },
    ],
  },
  {
    id: 'consistencia',
    inciso: 'VIII',
    nome: 'Consistência',
    categoria: 'dados',
    definicao:
      'medida em que as informações referentes ao mesmo evento ou fato estão padronizadas e livres de contradições, mesmo quando geradas por diferentes fontes ou métodos',
    coleta: 'automatica',
    dqDimensions: ['CONSISTENCY', 'UNIQUENESS', 'CONSISTENCIA'],
    fontes: ['Dataplex DataScan (qualidade de dados)'],
    comoEMedido:
      'Percentual de regras de qualidade aprovadas na última execução dos DataScans (dimensões CONSISTENCY e UNIQUENESS).',
    lacuna:
      'A consistência entre fontes distintas depende de regras de reconciliação definidas pela instituição.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, somando as dimensões CONSISTENCY, UNIQUENESS e CONSISTENCIA.',
      },
      {
        recurso: 'Regras incluídas e excluídas',
        acao: 'Cada regra executada tem peso igual (critério do Dataplex). Regras suspensas, regras sem execução e scans duplicados ignorados ficam fora do cálculo.',
      },
    ],
  },
  {
    id: 'integridade',
    inciso: 'IX',
    nome: 'Integridade',
    categoria: 'dados',
    definicao:
      'propriedade pela qual se assegura que a informação é autêntica e que não foi modificada de maneira não autorizada ou acidental',
    coleta: 'declaratoria',
    dqDimensions: ['INTEGRIDADE'],
    fontes: [],
    comoEMedido: null,
    lacuna:
      'Não há regras marcadas com a dimensão INTEGRIDADE no escopo. Depende dos controles da instituição contra modificação não autorizada ou acidental e das suas trilhas de verificação.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans — dimensão personalizada)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, filtrando regras com dimension = INTEGRIDADE.',
      },
      {
        recurso: 'Sem fonte automática',
        acao: 'O painel lê apenas o resultado das regras cadastradas pela instituição (por exemplo, conferência de hash e de revisões autorizadas). Regras suspensas ou sem execução ficam fora; sem regras executadas, nenhum percentual é calculado.',
      },
    ],
  },
  {
    id: 'rastreabilidade',
    inciso: 'X',
    nome: 'Rastreabilidade',
    categoria: 'governanca',
    definicao:
      'condições que permitam rastrear a informação desde a origem até a sua disponibilização ao usuário final',
    coleta: 'parcial',
    dqDimensions: ['RASTREABILIDADE'],
    fontes: ['Data Lineage API'],
    comoEMedido: 'Percentual de tabelas do escopo com origem registrada na Data Lineage API.',
    lacuna:
      'Cobre apenas as transformações registradas no Google Cloud. Os trechos fora da plataforma (sistemas de origem e entrega ao usuário final) precisam ser documentados pela instituição.',
    medicao: [
      {
        recurso: 'Fórmula (Data Lineage API — searchLinks)',
        acao: '(Tabelas com ao menos uma origem upstream registrada ÷ tabelas consultadas na Data Lineage API) × 100, lendo a primeira página de elos (até 50) na localização da tabela.',
      },
      {
        recurso: 'Tratamento de erros',
        acao: 'Quando os metadados do BigQuery não puderam ser lidos (localização desconhecida) ou a consulta falhou, a tabela fica fora do cálculo e aparece como não verificada.',
      },
    ],
  },
  {
    id: 'relevancia',
    inciso: 'XI',
    nome: 'Relevância',
    categoria: 'governanca',
    definicao:
      'capacidade de fornecer informações úteis, que possam influenciar a tomada de decisões pelos usuários',
    coleta: 'parcial',
    dqDimensions: ['RELEVANCIA'],
    fontes: ['Knowledge Catalog (aspecto usage)'],
    comoEMedido:
      'Percentual de tabelas do escopo com consultas registradas nos últimos 30 dias (aspecto usage do Knowledge Catalog).',
    lacuna:
      'O uso técnico da tabela não comprova que a informação é útil para a tomada de decisões pelos usuários; a contagem de consultas é a informada pelo catálogo e pode incluir consultas automatizadas.',
    medicao: [
      {
        recurso: 'Fórmula (Knowledge Catalog — aspecto usage)',
        acao: '(Tabelas com total_queries maior que zero no intervalo 30d ÷ tabelas consultadas no catálogo) × 100, lido em entries.get (view=ALL).',
      },
      {
        recurso: 'Sinal informativo e ausências',
        acao: 'Nunca gera lacuna de governança. Tabelas sem a métrica informada (ou sem entrada 404) entram no denominador e são contadas à parte nas evidências; falhas de leitura ficam fora do cálculo.',
      },
    ],
  },
  {
    id: 'tempestividade',
    inciso: 'XII',
    nome: 'Tempestividade',
    categoria: 'dados',
    definicao:
      'fornecimento das informações em tempo hábil, no prazo estabelecido, observado um curto intervalo de tempo entre os fatos relatados e a data da prestação da informação, de modo a não comprometer sua utilidade aos usuários',
    coleta: 'parcial',
    dqDimensions: ['FRESHNESS', 'TIMELINESS', 'TEMPESTIVIDADE'],
    fontes: ['Dataplex DataScan (qualidade de dados)', 'BigQuery (data da última modificação)'],
    comoEMedido:
      'Percentual de regras de atualidade aprovadas (dimensão FRESHNESS), quando existirem. A data da última modificação das tabelas é exibida apenas como informação.',
    lacuna: 'O cumprimento dos prazos de remessa ao Banco Central do Brasil não é observável nesta plataforma.',
    medicao: [
      {
        recurso: 'Fórmula (Dataplex DataScans)',
        acao: '(Regras ativas aprovadas ÷ regras ativas executadas) × 100 na última execução do scan ativo de cada tabela, somando as dimensões FRESHNESS, TIMELINESS e TEMPESTIVIDADE (regras suspensas e sem execução ficam fora).',
      },
      {
        recurso: 'Data de modificação (BigQuery — tables.get)',
        acao: 'O campo lastModifiedTime das tabelas lidas aparece apenas nas evidências coletadas e não entra no cálculo do percentual.',
      },
    ],
  },
]);

/** Índice NOME_DIMENSAO_DATAPLEX -> id da dimensão da Resolução. */
function buildDqDimensionIndex(dimensions = DIMENSIONS) {
  const index = new Map();
  for (const d of dimensions) {
    for (const name of d.dqDimensions) {
      index.set(String(name).toUpperCase(), d.id);
    }
  }
  return index;
}

module.exports = { NORMA, DIMENSIONS, buildDqDimensionIndex };
