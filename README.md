# iBooks para iOS

Versão nativa do iBooks para iPhone e iPad. Explore lançamentos e gêneros, pesquise por título, autor ou ISBN, veja capas, avaliações e sinopses e encontre livros na Google Play Livros. Deslize para a direita em Descobrir para salvar, para a esquerda para descartar e para a esquerda em Quero Ler para remover. A lista é gravada no aparelho e fica disponível offline, com os metadados já salvos. A busca, as capas remotas e a atualização dos detalhes dependem de rede.

## Executar

Em um Mac, use **Xcode 26.2 ou posterior** com um simulador iOS instalado. O projeto usa Swift 6 em modo de concorrência estrita e tem iOS 17 como versão mínima.

1. Abra `iBooks.xcodeproj`.
2. Selecione o esquema **iBooks** e um iPhone Simulator.
3. Pressione **Cmd+R**. Para usar um aparelho, selecione seu time em **Signing & Capabilities** e ajuste o identificador do app se necessário.

O catálogo consulta a [Google Books API](https://developers.google.com/books/docs/v1/reference/volumes/list). Consultas sem chave dependem da disponibilidade da API. Se necessário, copie `Config/Local.example.xcconfig` para `Config/Local.xcconfig` e preencha `GOOGLE_BOOKS_KEY` com uma chave restrita à API e com quota adequada. Chaves incorporadas ao app podem ser extraídas. Mantenha `GEMINI_API_KEY` exclusivamente fora do cliente.

## Arquitetura

- **IBooksCore** é um pacote Swift local. Contém o modelo de domínio, o ViewModel observável, contratos de catálogo e persistência, adaptadores REST e configuração remota.
- **iBooksApp** compõe dependências e apresenta a interface SwiftUI. A navegação usa `TabView` e `NavigationStack`. O estado do ViewModel está no ator principal e as operações de disco são serializadas por um ator com gravação atômica.
- Foi escolhido **MVVM com injeção por inicializador**. A separação permite substituir REST e armazenamento nos testes. A lista de leitura é pequena e indexada pelo ID do Google Books. Caso o volume de dados exija consultas ou migrações mais complexas, o contrato de persistência permite trocar o arquivo JSON por outro armazenamento.

## Serviços opcionais

| Configuração | Contrato | Comportamento padrão |
| --- | --- | --- |
| `FLAGS_ENDPOINT` | GET HTTPS com `{"suggestions":true,"alternateDiscoveryPercentage":20}` | Sugestões habilitadas e variante de controle. O teste A/B muda a ordem de gêneros e sugestões, com divisão estável por instalação. |
| `SUGGESTIONS_ENDPOINT` | GET HTTPS com `{"titles":["Torto Arado","O Alienista"]}` | Sugestões editoriais locais quando o endereço estiver ausente, inacessível ou retornar uma lista vazia. |
| `TELEMETRY_ENDPOINT` | POST JSON, por exemplo `{"name":"bookSaved","variant":"control"}` ou `{"name":"crashDiagnostic","count":1}` | Eventos ficam no log local do sistema. A integração opcional envia nome do evento, variante e contagem de diagnósticos MetricKit, conforme aplicável. |

Os eventos de telemetria do app excluem termos de busca, títulos, IDs de livros e identificadores de instalação. A configuração do coletor e as declarações de privacidade da distribuição devem refletir os dados efetivamente recebidos pelo serviço escolhido.

Para gerar sugestões com Gemini, configure `GEMINI_API_KEY` em um ambiente de geração confiável com Node.js 22+ e execute a partir da raiz do repositório:

```sh
node tools/suggestions.mjs dist/suggestions.json
```

Revise os títulos gerados e publique o JSON em um endereço HTTPS. Configure esse endereço em `SUGGESTIONS_ENDPOINT`. `GEMINI_MODEL` permite selecionar outro modelo compatível com saída estruturada. Em falhas do Gemini, o gerador preserva o arquivo anterior. [Documentação de chaves do Gemini](https://ai.google.dev/gemini-api/docs/api-key)

## Verificação e distribuição

A partir da raiz do repositório:

```sh
swift test
swiftlint lint --strict
node --test tools/suggestions.test.mjs
xcodebuild -project iBooks.xcodeproj -scheme iBooks -showdestinations
xcodebuild test -project iBooks.xcodeproj -scheme iBooks \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO
```

Use um destino listado pelo Xcode caso o iPhone 17 não esteja disponível. Os testes de interface usam um catálogo fixo e um arquivo de leitura isolado por execução. O teste de snapshot compara os rótulos de acessibilidade da tela de detalhes e anexa uma captura ao resultado do XCTest para revisão visual. O fluxo do GitHub Actions executa lint, testes e build do simulador e salva o `.xcresult`.

Para TestFlight, configure a assinatura de distribuição no Xcode, registre o bundle ID no App Store Connect e configure `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_KEY_FILE` e `IBOOKS_BUILD_NUMBER` no ambiente. Use um número de build superior ao último enviado. Execute `bundle install` e `bundle exec fastlane beta` na raiz do repositório. A lane gera um IPA assinado e envia o build ao TestFlight. [Documentação do Fastlane](https://docs.fastlane.tools/actions/upload_to_testflight/)
