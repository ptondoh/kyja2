import os
import socket
import subprocess
import sys
import time
from pathlib import Path

import pytest
import requests
from playwright.sync_api import sync_playwright

from tests.conftest import make_admin  # noqa: F401  (réutilisé par les tests e2e)

ROOT = Path(__file__).resolve().parents[2]
SHOTS = Path(os.environ.get("E2E_SHOTS", ROOT / "tmp_uploads" / "shots"))


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


@pytest.fixture(scope="session")
def base_url():
    port = _free_port()
    proc = subprocess.Popen(  # nosec B603
        [sys.executable, "-m", "uvicorn", "app.main:app", "--port", str(port), "--log-level", "warning"],
        cwd=ROOT,
    )
    url = f"http://127.0.0.1:{port}"
    for _ in range(200):  # jusqu'à ~40 s : le démarrage est lent sur une petite machine
        try:
            if requests.get(f"{url}/health", timeout=1).status_code == 200:
                break
        except requests.RequestException:
            time.sleep(0.2)
    else:
        proc.kill()
        raise RuntimeError("le serveur de test n'a pas démarré")
    yield url
    proc.terminate()
    proc.wait(timeout=10)


@pytest.fixture(scope="session")
def browser():
    with sync_playwright() as p:
        # E2E_HEADED=1 : fenêtre visible ; E2E_SLOWMO=500 : ralentit chaque action (en ms).
        # E2E_CHANNEL : « msedge » par défaut (Windows) ; sous Linux, E2E_CHANNEL=chromium (playwright install chromium).
        channel = os.environ.get("E2E_CHANNEL", "msedge")
        b = p.chromium.launch(
            channel=None if channel == "chromium" else channel,
            headless=os.environ.get("E2E_HEADED") != "1",
            slow_mo=int(os.environ.get("E2E_SLOWMO", "0")),
        )
        yield b
        b.close()


@pytest.fixture
def page(browser, base_url):
    ctx = browser.new_context(base_url=base_url, viewport={"width": 1280, "height": 900})
    pg = ctx.new_page()
    pg.console_errors = []
    pg.on("console", lambda m: pg.console_errors.append(m.text) if m.type == "error" else None)
    pg.on("pageerror", lambda e: pg.console_errors.append(str(e)))
    SHOTS.mkdir(parents=True, exist_ok=True)
    yield pg
    ctx.close()


@pytest.fixture
def shot(page):
    def _shot(name: str, full_page: bool = True):
        page.screenshot(path=str(SHOTS / f"{name}.png"), full_page=full_page)

    return _shot


def pick_day(page, iso_day: str) -> None:
    """Clique un jour du calendrier mensuel (avance de mois si besoin) ; les heures se chargent ensuite."""
    day = page.locator(f"label.day:has(input[value='{iso_day}'])")
    for _ in range(4):
        if day.count():
            day.click()
            return
        page.click("button[aria-label='Mois suivant']")
        try:  # le mois suivant arrive par HTMX : on attend le jour (machine lente) au lieu d'un délai fixe
            day.wait_for(state="attached", timeout=4000)
        except Exception:  # noqa: BLE001 - le jour n'est pas dans ce mois : on passe au suivant
            pass
    if day.count():
        day.click()
        return
    raise AssertionError(f"jour {iso_day} introuvable dans le calendrier")


def choose_hairdresser(page, choice_locator) -> None:
    """Choisit une coiffeuse puis attend le rechargement du calendrier (ses jours disponibles changent)."""
    with page.expect_response(lambda r: "/bookings/calendar" in r.url and r.status == 200):
        choice_locator.click()


def confirm_catalog_booking(page) -> None:
    """Confirme une coiffure du catalogue : la fenêtre « le prix est estimatif » s'ouvre, on l'accepte."""
    page.click("text=Confirmer la réservation")
    dialog = page.locator("#price-dialog")
    dialog.wait_for(state="visible")
    dialog.locator("text=J'ai compris, confirmer").click()
