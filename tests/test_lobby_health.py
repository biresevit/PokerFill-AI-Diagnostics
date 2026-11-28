"""lobby_health names why no PC can list the lobby, without log collection (site 1006, 2026-11-28)."""
from datetime import datetime, timedelta, timezone

from pokerfill_ai.integrations.pokerfill.data import lobby_cause, lobby_health

NOW = datetime.now(timezone.utc).replace(tzinfo=None)


class FakeDb:
    def __init__(self, age, machines):
        self.age, self.machines = age, machines

    def one(self, sql, *params):
        return {'LastSnapshotUtc': None if self.age is None else NOW - timedelta(seconds=self.age), 'AgeSeconds': self.age}

    def rows(self, sql, *params):
        return self.machines


def pc(code=None, seen=NOW):
    return {'MachineId': 1030, 'LobbyErrorCode': code, 'LobbyErrorSinceUtc': NOW - timedelta(hours=2), 'LobbyErrorUtc': seen if code else None}


def test_an_expired_client_api_key_is_the_reported_cause():
    health = lobby_health(FakeDb(7800, [pc('API_KEY_EXPIRED')]), 1006)
    assert health['Stale'] and health['Reports'][0]['Category'] == 'credential'
    assert "client API key for this site has expired (API_KEY_EXPIRED)" in health['Conclusion']
    assert 'confirmed ring entries read 0' in health['Conclusion']


def test_a_stale_lobby_without_a_report_points_to_the_logs():
    health = lobby_health(FakeDb(7800, [pc()]), 1006)
    assert health['Reports'] == [] and 'none reports a cause' in health['Conclusion']
    # A report older than three minutes is from a scan loop that no longer runs.
    assert lobby_health(FakeDb(7800, [pc('API_KEY_EXPIRED', NOW - timedelta(minutes=10))]), 1006)['Reports'] == []


def test_a_fresh_lobby_or_no_online_pc():
    assert 'fresh' in lobby_health(FakeDb(30, [pc()]), 1006)['Conclusion']
    assert 'no enabled PC is online' in lobby_health(FakeDb(None, []), 1006)['Conclusion']


def test_codes_map_to_categories():
    assert lobby_cause('HTTP_403')[0] == 'credential'
    assert lobby_cause('RATE_LIMIT_EXCEEDED')[0] == 'rate_limit'
    assert lobby_cause('SCAN_TIMEOUT')[0] == 'unavailable'
    assert lobby_cause('MAINTENANCE_SCHEDULED')[0] == 'platform'
    assert lobby_cause('SOMETHING')[0] == 'refused'
