import importlib.util
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location('provider_usage', Path(__file__).resolve().parents[1] / 'provider_usage.py')
usage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(usage)


class UsageTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name)
        self.path = self.home / '.claude.json'
        self.cache = {'accountUuid': 'account-private', 'fetchedAtMs': 1767225600000, 'utilization': {
            'five_hour': {'utilization': 100, 'resets_at': '2026-01-01T06:00:00+01:00'},
            'seven_day': {'utilization': 12.5, 'resets_at': '2026-01-08T00:00:00Z'},
            'extra_usage': {'used_credits': 900, 'secret': 'private'}}}
        self.config = {'oauthAccount': {'organizationType': 'claude_team', 'accountUuid': 'account-private',
                                        'emailAddress': 'private@example.com'},
                       'cachedUsageUtilization': self.cache, 'unused': 'private'}

    def read(self):
        self.path.write_text(json.dumps(self.config))
        return usage.claude_usage(self.path)

    def test_only_team_allowances_leave_the_reader_and_keep_original_timestamps(self):
        self.assertEqual(self.read(), {'checked': 1767225600000, 'windows': [
            {'label': '5 hours', 'percent': 0, 'reset': 1767243600000},
            {'label': 'Weekly', 'percent': 87.5, 'reset': 1767830400000}]})

    def test_ignore_account_switch_missing_timestamp_and_wrong_plan(self):
        for key, value in [('accountUuid', 'another'), ('accountUuid', None),
                           ('fetchedAtMs', None), ('fetchedAtMs', 9999999999999)]:
            with patch.dict(self.cache, {key: value}):
                self.assertIsNone(self.read())
        self.config['oauthAccount']['organizationType'] = 'personal'
        self.assertIsNone(self.read())

    def test_invalid_quota_does_not_hide_the_other_window(self):
        for bad in [True, float('nan'), -1, 150, '12', None]:
            self.cache['utilization']['five_hour']['utilization'] = bad
            self.assertEqual([w['label'] for w in self.read()['windows']], ['Weekly'])
        self.cache['utilization']['seven_day'] = {'utilization': 0, 'resets_at': None}
        self.assertEqual(self.read()['windows'][0]['percent'], 100)

    def test_usage_request_has_no_prompt_or_ssh_and_rereads_the_team_cache(self):
        self.read()
        def update(command, **kwargs):
            self.assertEqual(command[0], str(self.home / '.local/bin/claude'))
            self.assertIn('--safe-mode', command)
            self.assertIn('--no-session-persistence', command)
            self.assertEqual(command[command.index('--tools') + 1], '')
            self.assertEqual(json.loads(kwargs['input']), {
                'type': 'control_request', 'request_id': 'usage',
                'request': {'subtype': 'get_usage', 'skip_behaviors': True}})
            self.assertNotIn('ANTHROPIC_API_KEY', kwargs['env'])
            self.assertNotIn('CLAUDE_CODE_OAUTH_TOKEN', kwargs['env'])
            self.assertEqual(kwargs['stdout'], subprocess.DEVNULL)
            self.assertEqual(kwargs['stderr'], subprocess.DEVNULL)
            self.cache['fetchedAtMs'] += 1000
            self.cache['utilization']['five_hour'] = {'utilization': 0, 'resets_at': None}
            self.path.write_text(json.dumps(self.config))

        with patch.object(Path, 'home', return_value=self.home), \
                patch('sys.argv', ['provider_usage.py', '--refresh-claude']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                patch.object(subprocess, 'run', side_effect=update) as run:
            usage.main()
            run.assert_called_once()
            data = json.loads(stdout.getvalue())['claude']
            self.assertEqual(data['checked'], 1767225601000)
            self.assertEqual(data['windows'][0]['percent'], 100)
            self.assertNotIn('private', stdout.getvalue())

    def test_no_request_for_personal_account_and_no_result_after_account_switch(self):
        def switch(home):
            self.config['oauthAccount']['accountUuid'] = self.cache['accountUuid'] = 'another'
            self.path.write_text(json.dumps(self.config))
        with patch.object(usage, 'request_claude_usage', side_effect=switch) as request:
            with patch.dict(self.config['oauthAccount'], organizationType='personal'):
                self.read()
                self.assertIsNone(usage.claude_usage(self.path, refresh=True))
                request.assert_not_called()
            self.read()
            self.assertIsNone(usage.claude_usage(self.path, refresh=True))
            request.assert_called_once()

    def test_claude_timeout_does_not_expose_details_or_invoke_ssh(self):
        self.read()
        with patch.object(Path, 'home', return_value=self.home), \
                patch('sys.argv', ['provider_usage.py', '--refresh-claude']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                patch.object(subprocess, 'run', side_effect=subprocess.TimeoutExpired('private', 15)) as run:
            usage.main()
            run.assert_called_once()
            self.assertEqual(json.loads(stdout.getvalue()), {'claude': None})

    def test_openai_refresh_runs_only_the_billing_reader_and_filters_account_details(self):
        account = {'checked_at': '2026-01-01T00:00:00Z', 'label': 'private@example.com', 'windows': [
            {'label': 'Credits', 'unit': 'usd', 'remaining': 3, 'limit': 5, 'remaining_percent': 60,
             'expiring_remaining': 2, 'expires_at': '2026-01-08T00:00:00Z'}]}
        output = {'data': {'email': 'private@example.com', 'providers': {
            'openai_api': {'status': 'ok', 'accounts': [account]}, 'google_api': {'secret': 'private'}}}}
        with patch.object(Path, 'home', return_value=self.home), \
                patch('sys.argv', ['provider_usage.py', '--refresh-openai']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                patch.object(usage, 'claude_usage') as claude, \
                patch.object(subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, json.dumps(output))) as run:
            usage.main()
            claude.assert_not_called()
            run.assert_called_once()
            self.assertEqual(run.call_args.args[0], [str(self.home / '.local/bin/provider-api-credits'),
                                                     'collect', '--openai-only', '--upload'])
            self.assertNotIn('private', stdout.getvalue())
            result = json.loads(stdout.getvalue())['openai']
            self.assertEqual(result['checked'], 1767225600000)
            self.assertEqual(result['windows'][0]['currency'], '$')
            self.assertEqual(result['windows'][0]['expiring'], 2)

    def test_combined_refresh_accepts_each_fresh_balance_independently(self):
        account = {'checked_at': '2026-01-01T00:00:00Z', 'label': 'private@example.com', 'windows': [
            {'label': 'Credits', 'unit': 'eur', 'remaining': 3, 'limit': 5, 'remaining_percent': 60}]}
        output = {'data': {'email': 'private@example.com', 'providers': {
            'openai_api': {'status': 'error', 'accounts': [account]},
            'google_api': {'status': 'ok', 'accounts': [account]},
            'chatgpt': {'status': 'ok', 'accounts': [account]}}}}
        with patch.object(Path, 'home', return_value=self.home), \
                patch('sys.argv', ['provider_usage.py', '--refresh-credits']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                patch.object(usage, 'claude_usage') as claude, \
                patch.object(subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, json.dumps(output))) as run:
            usage.main()
            claude.assert_not_called()
            run.assert_called_once()
            self.assertEqual(run.call_args.args[0], [str(self.home / '.local/bin/provider-api-credits'),
                                                     'collect', '--upload'])
            self.assertNotIn('private', stdout.getvalue())
            result = json.loads(stdout.getvalue())['credits']
            self.assertEqual(list(result), ['google_api'])
            self.assertEqual(result['google_api']['windows'][0]['currency'], '€')

    def test_failed_billing_check_only_emits_a_failure(self):
        with patch('sys.argv', ['provider_usage.py', '--refresh-openai']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                patch.object(subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'private')) as run:
            usage.main()
            run.assert_called_once()
            self.assertEqual(json.loads(stdout.getvalue()), {'openai': None})

    def test_server_cannot_override_local_claude_or_inject_account_details(self):
        result = usage.remote_usage({'checked_at': None, 'providers': [
            {'id': 'claude', 'accounts': [{'label': 'private'}]},
            {'id': 'google_api', 'status': 'error', 'last_success': '2026-01-01T00:00:00Z',
             'accounts': [{'label': 'private', 'windows': [
                 {'label': 'Credits', 'unit': 'eur', 'remaining': 3, 'limit': 5,
                  'remaining_percent': 60, 'expires_at': '2026-01-08T00:00:00Z', 'token': 'private'}]}]}]})
        self.assertEqual(list(result['providers']), ['google_api'])
        self.assertNotIn('private', json.dumps(result))
        row = result['providers']['google_api']
        self.assertTrue(row['failed'])
        self.assertEqual(row['windows'][0]['currency'], '€')
        self.assertEqual(row['windows'][0]['expires'], 1767830400000)

    def test_offline_ssh_has_no_claude_input_and_local_usage_still_arrives(self):
        self.read()
        for refresh in (False, True):
            with patch.object(Path, 'home', return_value=self.home), \
                    patch('sys.argv', ['provider_usage.py'] + (['--refresh'] if refresh else [])), \
                    patch('sys.stdout', new_callable=io.StringIO) as stdout, \
                    patch.object(subprocess, 'run', side_effect=subprocess.TimeoutExpired('private', 5)) as run:
                usage.main()
                run.assert_called_once()
                self.assertEqual(run.call_args.args[0][-3:], ['private', 'provider-usage', 'collect' if refresh else 'status'])
                self.assertEqual(run.call_args.kwargs['stdin'], subprocess.DEVNULL)
                self.assertNotIn('input', run.call_args.kwargs)
                self.assertNotIn('account-private', str(run.call_args))
                local, remote = map(json.loads, stdout.getvalue().splitlines())
                self.assertEqual(local['claude']['windows'][0]['percent'], 0)
                self.assertEqual(remote, {'offline': True})

    def test_missing_local_file_still_returns_server_data(self):
        with patch.object(Path, 'home', return_value=self.home), patch('sys.argv', ['provider_usage.py']), \
                patch('sys.stdout', new_callable=io.StringIO) as stdout, patch.object(usage, 'fetch', return_value={'providers': {}}):
            usage.main()
            self.assertEqual(list(map(json.loads, stdout.getvalue().splitlines())), [{'claude': None}, {'providers': {}}])


if __name__ == '__main__':
    unittest.main()
