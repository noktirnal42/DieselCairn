#!/usr/bin/env python3
"""Build and smoke-test DieselCairn's stdio MCP server without vehicle I/O."""

import base64
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
subprocess.run(["swift", "build", "--product", "DieselCairnMCP"], cwd=ROOT, check=True)
server = subprocess.Popen(
    [str(ROOT / ".build/debug/DieselCairnMCP")],
    cwd=ROOT,
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
)


def receive():
    header = bytearray()
    while not header.endswith(b"\r\n\r\n"):
        byte = server.stdout.read(1)
        if not byte:
            raise AssertionError(f"MCP server exited unexpectedly ({server.poll()})")
        header.extend(byte)
    length = int(
        next(
            line.split(b":", 1)[1].strip()
            for line in header.split(b"\r\n")
            if line.lower().startswith(b"content-length:")
        )
    )
    return json.loads(server.stdout.read(length))


def rpc(request_id, method, params=None):
    body = json.dumps(
        {"jsonrpc": "2.0", "id": request_id, "method": method, "params": params or {}},
        separators=(",", ":"),
    ).encode()
    server.stdin.write(b"Content-Length: " + str(len(body)).encode() + b"\r\n\r\n" + body)
    server.stdin.flush()
    return receive()


def call(request_id, name, arguments=None):
    response = rpc(
        request_id,
        "tools/call",
        {"name": name, "arguments": arguments or {}},
    )
    if "error" in response:
        return response["error"]
    text = response["result"]["content"][0]["text"]
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


try:
    initialized = rpc(1, "initialize", {"protocolVersion": "2025-03-26"})
    assert initialized["result"]["serverInfo"]["name"] == "dieselcairn"
    tools = rpc(2, "tools/list")["result"]["tools"]
    assert len(tools) >= 20
    profile = call(3, "vehicle_get_profile")
    assert profile["transmissionModel"] == "3000PTS"

    state = call(4, "simulator_connect", {"scenario": "Road cruise"})
    assert state["connected"] and state["running"]
    frame = call(
        5,
        "simulator_send_frame",
        {"pgn": 61444, "sourceAddress": 0, "priority": 3, "payload": [255, 255, 255, 64, 31, 255, 255, 255]},
    )
    assert frame["accepted"]
    j1587 = call(6, "simulator_send_j1587", {"mid": 128, "data": [16, 42]})
    assert j1587["bytes"] == "80 10 2A 46"

    invalid_calls = [
        ("simulator_send_frame", {"pgn": 61444, "sourceAddress": 0, "priority": 256, "payload": [255] * 8}),
        ("simulator_send_frame", {"pgn": 61444, "sourceAddress": 256, "priority": 3, "payload": [255] * 8}),
        ("simulator_connect", {"scenario": "invented"}),
        ("simulator_load_replay", {"frames": [{"identifier": 4294967295, "payload": [0]}]}),
        ("simulator_set_controls", {"gear": 1e300}),
        ("simulator_set_controls", {"j1708Priority": 1e300}),
        ("simulator_set_controls", {"bitrate": 250000.5}),
        ("simulator_send_frame", {"pgn": 61444.5, "sourceAddress": 0, "priority": 3, "payload": [255] * 8}),
    ]
    for request_id, (name, arguments) in enumerate(invalid_calls, 7):
        assert call(request_id, name, arguments).get("code") == -32000
        assert server.poll() is None

    decimal_pgn = call(15, "simulator_send_frame", {"pgn": "61444", "sourceAddress": 0, "priority": 3, "payload": [255] * 8})
    assert decimal_pgn["accepted"] and decimal_pgn["frame"]["pgn"] == "0F004"

    injected = call(16, "simulator_send_fault_code", {"spn": 110, "fmi": 0, "occurrenceCount": 3})
    assert injected["faults"][0]["code"] == "SPN 110 · FMI 0"
    assert "Engine Coolant Temperature" in injected["faults"][0]["description"]
    cleared = call(17, "simulator_clear_faults")
    assert cleared["faults"] == []

    source = 0x80
    bam_frames = [
        {"identifier": (3 << 26) | (0xECFF << 8) | source, "payload": [0x20, 9, 0, 2, 0xFF, 0xCA, 0xFE, 0]},
        {"identifier": (3 << 26) | (0xEBFF << 8) | source, "payload": [1, 1, 2, 3, 4, 5, 6, 7]},
        {"identifier": (3 << 26) | (0xEBFF << 8) | source, "payload": [2, 8, 9, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]},
    ]
    replay = call(19, "simulator_load_replay", {"frames": bam_frames})
    assert replay["transportMessages"] == [{"sourceAddress": source, "pgn": "0FECA", "payload": "01 02 03 04 05 06 07 08 09", "source": "REPLAY", "timestamp": replay["transportMessages"][0]["timestamp"]}]

    payload = b"qa-only-calibration-fixture"
    project = call(
        18,
        "flash_build_project",
        {"payloadBase64": base64.b64encode(payload).decode(), "module": "Engine ECM", "filename": "fixture.bin"},
    )
    valid = call(19, "flash_validate_project", {"projectJSON": json.dumps(project)})
    assert valid["validProject"] and valid["payloadBytes"] == len(payload)
    capability = call(20, "flash_write_capability")
    assert capability["available"] is False and "no live write command" in capability["reason"].lower()

    vin = "1F7ABC12345678901"
    updated_profile = call(
        21,
        "vehicle_update_profile",
        {
            "fields": {
                "vin": vin,
                "year": "2009",
                "make": "International",
                "model": "RE300",
                "engineECMSerial": "QA-ECM-001",
                "engineCalibrationID": "QA-CAL-001",
            }
        },
    )
    assert updated_profile["engineECMSerial"] == "QA-ECM-001"
    target = {
        "vehicleVINDigest": hashlib.sha256(vin.encode()).hexdigest(),
        "modelYear": 2009,
        "make": "International",
        "model": "RE300",
        "module": "engineECM",
        "moduleSerial": "QA-ECM-001",
        "calibrationID": "QA-CAL-001",
    }
    issued_at = "2026-12-10T00:00:00Z"
    target_identifier = f"reflash:engineECM:QA-ECM-001:QA-CAL-001:{target['vehicleVINDigest']}"
    wrong_target_authorization = call(
        22,
        "reflash_authorize",
        {
            "target": target,
            "evidence": [
                {
                    "identifier": "qa.fixture.compliance",
                    "kind": "complianceReview",
                    "status": "approved",
                    "scope": "programming",
                    "targetIdentifier": target_identifier,
                    "issuer": "MCP QA fixture",
                    "issuedAt": issued_at,
                },
                {
                    "identifier": "qa.fixture.customer",
                    "kind": "customerAuthorization",
                    "status": "approved",
                    "scope": "programming",
                    "targetIdentifier": "reflash:engineECM:WRONG:QA-CAL-001:" + target["vehicleVINDigest"],
                    "issuer": "MCP QA fixture",
                    "issuedAt": issued_at,
                },
            ],
        },
    )
    assert wrong_target_authorization["decision"] == "rejected"
    assert "authorization" not in wrong_target_authorization

    authorization = call(
        23,
        "reflash_authorize",
        {
            "target": target,
            "evidence": [
                {
                    "identifier": "qa.fixture.compliance",
                    "kind": "complianceReview",
                    "status": "approved",
                    "scope": "programming",
                    "targetIdentifier": target_identifier,
                    "issuer": "MCP QA fixture",
                    "issuedAt": issued_at,
                },
                {
                    "identifier": "qa.fixture.customer",
                    "kind": "customerAuthorization",
                    "status": "approved",
                    "scope": "programming",
                    "targetIdentifier": target_identifier,
                    "issuer": "MCP QA fixture",
                    "issuedAt": issued_at,
                },
            ],
        },
    )
    assert authorization["decision"] == "approved"
    assert authorization["liveWriteAuthorized"] is False
    assert authorization["protocolAuthenticationStatus"] == "notAttempted"

    reflash_project = call(
        24,
        "flash_build_project",
        {"payloadBase64": base64.b64encode(payload).decode(), "module": "Engine ECM", "filename": "fixture.bin"},
    )
    dry_run = call(
        25,
        "reflash_write",
        {
            "authorizationId": authorization["authorization"]["authorizationID"],
            "projectJSON": json.dumps(reflash_project),
            "operatorIdentifier": "mcp-qa",
            "operatorConsent": True,
            "mode": "simulator",
        },
    )
    assert dry_run["liveWriteAvailable"] is False
    assert dry_run["outcome"]["state"] == "completed"
    assert dry_run["outcome"]["operationLog"]["protocolAuthenticationStatus"] == "notAttempted"
    assert len(dry_run["outcome"]["operationLog"]["logDigest"]) == 64
    assert dry_run["logDigestValid"] is True
    print("PASS: MCP initialization, virtual J1939/J1587/BAM, SPN/FMI injection and simulator clear, validation boundaries, flash manifest integrity, simulator-only reflash authorization/write, journal digest, and live write boundary")
finally:
    server.terminate()
    server.wait(timeout=5)
