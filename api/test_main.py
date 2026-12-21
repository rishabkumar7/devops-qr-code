import pytest
from fastapi.testclient import TestClient

import main

client = TestClient(main.app)


@pytest.fixture
def uploads(monkeypatch):
    """Replace the S3 upload with a list, so tests never touch AWS."""
    saved = []
    monkeypatch.setattr(main.s3, "put_object", lambda **
                        kwargs: saved.append(kwargs))
    monkeypatch.setattr(main, "bucket_name", "test-bucket")
    monkeypatch.setenv("S3_PUBLIC_URL", "https://s3.example.com")
    return saved


def test_health():
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_generate_qr(uploads):
    response = client.post(
        "/generate-qr/", params={"url": "http://example.com"})

    assert response.status_code == 200
    assert response.json() == {
        "qr_code_url": "https://s3.example.com/test-bucket/qr_codes/example.com.png"
    }
    assert len(uploads) == 1
    assert uploads[0]["Bucket"] == "test-bucket"
    assert uploads[0]["ContentType"] == "image/png"


def test_generate_qr_requires_url(uploads):
    response = client.post("/generate-qr/")

    assert response.status_code == 422
    assert uploads == []


def test_generate_qr_reports_upload_failure(monkeypatch):
    def fail(**kwargs):
        raise RuntimeError("S3 is down")

    monkeypatch.setattr(main.s3, "put_object", fail)

    response = client.post(
        "/generate-qr/", params={"url": "http://example.com"})

    assert response.status_code == 500
