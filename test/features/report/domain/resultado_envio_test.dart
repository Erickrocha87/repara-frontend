import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';

void main() {
  final now = DateTime(2025, 1, 15, 10, 30);

  ResultadoEnvio resultado({
    String codigo = '00000001',
    StatusOcorrencia status = StatusOcorrencia.recebida,
    String? demandaId,
    int? relatos,
    bool? somado,
  }) => ResultadoEnvio(
    codigoRastreio: codigo,
    statusOcorrencia: status,
    registradoEm: now,
    demandaId: demandaId,
    relatosTotais: relatos,
    somadoAExistente: somado,
  );

  group('ResultadoEnvio', () {
    test('o contrato real é só status e código: o resto é opcional', () {
      final r = resultado();
      expect(r.demandaId, isNull);
      expect(r.relatosTotais, isNull);
      expect(r.somadoAExistente, isNull);
    });

    test('equality — mesmos valores são iguais', () {
      expect(resultado(), equals(resultado()));
    });

    test('equality — código e status contam', () {
      expect(resultado(), isNot(equals(resultado(codigo: '00000002'))));
      expect(
        resultado(),
        isNot(equals(resultado(status: StatusOcorrencia.novaDemanda))),
      );
    });

    test('equality — campos do mock contam', () {
      expect(
        resultado(),
        isNot(equals(resultado(demandaId: 'd-001', relatos: 5, somado: true))),
      );
    });

    test('hashCode — igual para instâncias iguais', () {
      expect(resultado().hashCode, equals(resultado().hashCode));
    });

    test(
      'toString — mascara o código de rastreio (credencial de consulta)',
      () {
        final texto = resultado().toString();
        expect(texto, contains('RPR-…01'));
        expect(texto, isNot(contains('00000001')));
      },
    );
  });

  group('StatusOcorrencia.deCodigo', () {
    test('converte os valores do contrato', () {
      expect(StatusOcorrencia.deCodigo('RECEBIDA'), StatusOcorrencia.recebida);
      expect(
        StatusOcorrencia.deCodigo('PROCESSANDO'),
        StatusOcorrencia.processando,
      );
      expect(
        StatusOcorrencia.deCodigo('ASSOCIADA'),
        StatusOcorrencia.associada,
      );
      expect(
        StatusOcorrencia.deCodigo('EM_REVISAO'),
        StatusOcorrencia.emRevisao,
      );
      expect(
        StatusOcorrencia.deCodigo('NOVA_DEMANDA'),
        StatusOcorrencia.novaDemanda,
      );
    });

    test('valor novo do servidor ou nulo vira desconhecido', () {
      expect(
        StatusOcorrencia.deCodigo('ARQUIVADA'),
        StatusOcorrencia.desconhecido,
      );
      expect(StatusOcorrencia.deCodigo(null), StatusOcorrencia.desconhecido);
      expect(
        StatusOcorrencia.deCodigo('recebida'),
        StatusOcorrencia.desconhecido,
      );
    });
  });
}
