from dataclasses import replace
from datetime import UTC, datetime

import pytest

from app.fieldwork.application.farmers import DeleteFarmer, GetFarmer, SaveFarmer
from app.fieldwork.application.ports import FarmerData, ScanRecord
from app.fieldwork.application.scans import SyncScan
from app.shared.domain.crop import Crop
from app.shared.domain.errors import NotFound

from .fakes import WORKER, FakeFieldworkUnitOfWork

OTHER_ORG = replace(WORKER, worker_id=9, tenant_id=8)


def normalise(phone: str) -> str:
    return "+256" + phone[-9:]


def add_farmer(uow, access=WORKER, phone="0772123456"):
    return SaveFarmer(uow, normalise)(access, FarmerData(name="Okello", phone=phone, village="Kasubi", district="Wakiso", notes=None))


def test_save_normalises_phone_and_commits():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    assert farmer.phone == "+256772123456" and farmer.tenant_id == 7 and uow.commits == 1


def test_save_without_phone():
    assert add_farmer(FakeFieldworkUnitOfWork(), phone=None).phone is None


def test_other_organisation_farmer_is_not_found():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    for action in (
        lambda: GetFarmer(uow)(OTHER_ORG, farmer.id),
        lambda: DeleteFarmer(uow)(OTHER_ORG, farmer.id),
        lambda: SaveFarmer(uow, normalise)(OTHER_ORG, FarmerData(name="x", phone=None, village=None, district=None, notes=None), farmer.id),
    ):
        with pytest.raises(NotFound) as error:
            action()
        assert (error.value.code, error.value.message) == ("not_found", "That farmer does not exist.")


def test_update_and_delete():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    updated = SaveFarmer(uow, normalise)(WORKER, FarmerData(name="Okello B", phone=None, village=None, district=None, notes="x"), farmer.id)
    assert updated.name == "Okello B" and updated.id == farmer.id
    DeleteFarmer(uow)(WORKER, farmer.id)
    with pytest.raises(NotFound):
        GetFarmer(uow)(WORKER, farmer.id)


def scan(client_id="phone-scan-0001", findings=({"class_id": "maize_rust", "certainty": "likely", "leaf_count": 3},)):
    return ScanRecord(
        id=None, tenant_id=0, farmer_id=0, worker_id=0, client_id=client_id, crop=Crop.maize,
        verdict="problem_found", primary_class=None, findings=list(findings), model_version="0.3.0",
        scanned_at=datetime(2026, 11, 13, 8, 0, tzinfo=UTC),
    )


def test_first_sync_stores_scan():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    stored, created = SyncScan(uow)(WORKER, farmer.id, scan())
    assert created and stored.id == 1
    assert (stored.tenant_id, stored.farmer_id, stored.worker_id) == (7, farmer.id, 1)
    assert stored.primary_class == "maize_rust"


def test_repeat_sync_returns_stored_scan():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    first, _ = SyncScan(uow)(WORKER, farmer.id, scan())
    again, created = SyncScan(uow)(WORKER, farmer.id, scan())
    assert not created and again == first and len(uow.scans.rows) == 1


def test_parallel_duplicate_returns_stored_scan():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    winner = replace(scan(), id=42, tenant_id=7, farmer_id=farmer.id)
    uow.scans.race_with = winner
    stored, created = SyncScan(uow)(WORKER, farmer.id, scan())
    assert not created and stored == winner and uow.rollbacks >= 1


def test_no_findings_has_no_primary_class():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    stored, _ = SyncScan(uow)(WORKER, farmer.id, scan(findings=()))
    assert stored.primary_class is None


def test_sync_to_other_organisation_farmer_not_found():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)
    with pytest.raises(NotFound):
        SyncScan(uow)(OTHER_ORG, farmer.id, scan())


def test_update_checks_farmer_before_phone():
    uow = FakeFieldworkUnitOfWork()
    farmer = add_farmer(uow)

    def reject_phone(raw: str) -> str:
        raise AssertionError("phone must not be checked for another organisation's farmer")

    bad = FarmerData(name="x", phone="12ab567", village=None, district=None, notes=None)
    for farmer_id in (farmer.id, 999):
        with pytest.raises(NotFound):
            SaveFarmer(uow, reject_phone)(OTHER_ORG, bad, farmer_id)
