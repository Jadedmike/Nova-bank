import 'dart:convert';

import 'package:bank_systm/data/remote/supabase/supabase_config.dart';
import 'package:flutter_test/flutter_test.dart';

String _buildSyntheticJwt(Map<String, Object?> payload) {
  String encodePart(Object? value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  final header = encodePart(<String, String>{'alg': 'HS256', 'typ': 'JWT'});
  final body = encodePart(payload);
  return '$header.$body.synthetic_signature';
}

void main() {
  group('SupabaseConfig', () {
    test(
      'accepts valid HTTPS configuration and trims surrounding whitespace',
      () {
        final config = SupabaseConfig(
          url: '  https://demo-project.supabase.co  ',
          anonKey: '  sb_publishable_demo_key_123  ',
          requireHttps: true,
        );

        expect(config.url, 'https://demo-project.supabase.co');
        expect(config.anonKey, 'sb_publishable_demo_key_123');
        expect(config.toString(), contains('https://demo-project.supabase.co'));
        expect(
          config.toString(),
          isNot(contains('sb_publishable_demo_key_123')),
        );
      },
    );

    test('rejects missing, empty, and whitespace-only URL or key', () {
      expect(
        () => SupabaseConfig.fromEnvironment(
          rawUrl: '',
          rawAnonKey: 'sb_publishable_demo_key_123',
        ),
        throwsArgumentError,
      );
      expect(
        () => SupabaseConfig.fromEnvironment(
          rawUrl: '   \t\n ',
          rawAnonKey: 'sb_publishable_demo_key_123',
        ),
        throwsArgumentError,
      );
      expect(
        () => SupabaseConfig.fromEnvironment(
          rawUrl: 'https://demo-project.supabase.co',
          rawAnonKey: '',
        ),
        throwsArgumentError,
      );
      expect(
        () => SupabaseConfig.fromEnvironment(
          rawUrl: 'https://demo-project.supabase.co',
          rawAnonKey: '   ',
        ),
        throwsArgumentError,
      );
      expect(() => SupabaseConfig.fromEnvironment(), throwsArgumentError);
    });

    test('rejects malformed URLs and unsupported schemes', () {
      for (final invalidUrl in <String>[
        'not-a-url',
        'https://',
        'ftp://demo-project.supabase.co',
        'ws://demo-project.supabase.co',
        '/relative/path',
      ]) {
        expect(
          () => SupabaseConfig(
            url: invalidUrl,
            anonKey: 'sb_publishable_demo_key_123',
            requireHttps: false,
          ),
          throwsArgumentError,
          reason: 'Expected "$invalidUrl" to be rejected',
        );
      }
    });

    test(
      'F-M1 / PHASE-03.7.1.2: release mode enforces HTTPS and rejects all local/non-routable host representations while debug mode preserves local dev URLs',
      () {
        // Release mode rejects non-HTTPS remote URLs.
        expect(
          () => SupabaseConfig(
            url: 'http://demo-project.supabase.co',
            anonKey: 'sb_publishable_demo_key_123',
            requireHttps: true,
          ),
          throwsArgumentError,
        );

        // Release mode rejects all local, loopback, unspecified, IPv4-mapped
        // IPv6 loopback, trailing-dot localhost, and Android emulator hosts
        // over both HTTP and HTTPS without echoing sensitive URL contents.
        const localOrNonRoutableUrls = <String>[
          'http://localhost',
          'http://localhost:54321',
          'https://localhost:54321',
          'https://LOCALHOST:54321',
          'https://localhost.',
          'https://localhost.:54321',
          'http://LOCALHOST.:54321',
          'http://127.0.0.1:54321',
          'https://127.0.0.1:54321',
          'http://127.0.0.2',
          'https://127.0.0.2:54321',
          'https://127.255.255.254',
          'http://0.0.0.0:54321',
          'https://0.0.0.0',
          'http://[::1]:54321',
          'https://[::1]',
          'https://[0:0:0:0:0:0:0:1]:54321',
          'http://[::]:54321',
          'https://[::]',
          'https://[0:0:0:0:0:0:0:0]',
          'http://[::ffff:127.0.0.1]:54321',
          'https://[::ffff:127.0.0.1]',
          'https://[::ffff:127.0.0.2]:54321',
          'https://[::ffff:7f00:1]:54321',
          'https://[0:0:0:0:0:ffff:127.0.0.1]:54321',
          'https://[::ffff:0.0.0.0]:54321',
          'https://[::ffff:10.0.2.2]:54321',
          'http://10.0.2.2:54321',
          'https://10.0.2.2',
        ];

        for (final localUrl in localOrNonRoutableUrls) {
          expect(
            () => SupabaseConfig(
              url: localUrl,
              anonKey: 'sb_publishable_demo_key_123',
              requireHttps: true,
            ),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.toString(),
                'toString',
                isNot(contains(localUrl)),
              ),
            ),
            reason: 'Release mode must reject local URL "$localUrl"',
          );

          // Debug/development mode allows these local endpoints.
          expect(
            SupabaseConfig(
              url: localUrl,
              anonKey: 'sb_publishable_demo_key_123',
              requireHttps: false,
            ).url,
            localUrl,
            reason: 'Debug mode must allow local URL "$localUrl"',
          );
        }

        // Release mode accepts valid HTTPS remote Supabase URLs (and does not
        // indiscriminately block non-loopback private HTTPS hosts).
        for (final allowedReleaseUrl in <String>[
          'https://demo-project.supabase.co',
          'https://10.0.0.5:8443',
          'https://192.168.1.50',
        ]) {
          expect(
            SupabaseConfig(
              url: allowedReleaseUrl,
              anonKey: 'sb_publishable_demo_key_123',
              requireHttps: true,
            ).url,
            allowedReleaseUrl,
          );
        }

        // Debug mode preserves existing remote HTTP contract.
        expect(
          SupabaseConfig(
            url: 'http://demo-project.supabase.co',
            anonKey: 'sb_publishable_demo_key_123',
            requireHttps: false,
          ).url,
          'http://demo-project.supabase.co',
        );
      },
    );

    test('rejects embedded sb_secret_ keys without exposing the secret', () {
      const secretKey = 'sb_secret_should_never_be_in_client';

      expect(
        () => SupabaseConfig(
          url: 'https://demo-project.supabase.co',
          anonKey: secretKey,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'toString',
            allOf(contains('[REDACTED]'), isNot(contains(secretKey))),
          ),
        ),
      );
    });

    test(
      'rejects legacy JWT service_role keys without exposing the secret',
      () {
        final serviceRoleJwt = _buildSyntheticJwt(<String, Object?>{
          'role': 'service_role',
          'iss': 'supabase',
        });

        expect(
          () => SupabaseConfig(
            url: 'https://demo-project.supabase.co',
            anonKey: serviceRoleJwt,
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.toString(),
              'toString',
              allOf(contains('[REDACTED]'), isNot(contains(serviceRoleJwt))),
            ),
          ),
        );
      },
    );

    test('accepts valid legacy JWT anon keys and publishable keys', () {
      final anonJwt = _buildSyntheticJwt(<String, Object?>{
        'role': 'anon',
        'iss': 'supabase',
      });

      final jwtConfig = SupabaseConfig(
        url: 'https://demo-project.supabase.co',
        anonKey: anonJwt,
      );
      expect(jwtConfig.anonKey, anonJwt);

      final publishableConfig = SupabaseConfig(
        url: 'https://demo-project.supabase.co',
        anonKey: 'sb_publishable_demo_key_123',
      );
      expect(publishableConfig.anonKey, 'sb_publishable_demo_key_123');
    });

    test(
      'handles malformed JWT payloads safely without crashing or leaking',
      () {
        const malformedJwt = 'header.!!!invalid-base64!!!.signature';

        final config = SupabaseConfig(
          url: 'https://demo-project.supabase.co',
          anonKey: malformedJwt,
        );
        expect(config.anonKey, malformedJwt);
        expect(config.toString(), isNot(contains(malformedJwt)));
      },
    );
  });
}
