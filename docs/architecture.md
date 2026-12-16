# Arquitetura inicial

`packages/core` contém lógica sem dependência de interface, rede ou dispositivo. As aplicações em `apps` serão responsáveis pela interface, persistência segura, acesso a ficheiros e rede e adaptação ao motor de reprodução de cada plataforma.

As integrações de fornecedores devem converter dados para modelos partilhados, sem expor credenciais em logs. A obtenção de listas remotas deve impor limites de tamanho e tempo, validar destinos e evitar que URLs não confiáveis exponham serviços locais. A reprodução deve reportar capacidades e erros reais de cada dispositivo.

As decisões de frameworks, armazenamento, contas, distribuição e motores de vídeo continuam abertas até serem avaliadas em protótipos representativos. Não se assume que uma implementação web suporte todos os protocolos ou codecs requeridos.
