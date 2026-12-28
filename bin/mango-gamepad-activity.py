#!/usr/bin/python

import logging
import os
import subprocess
import time

import evdev
from evdev import ecodes


DEVICE_PATH = (
    "/dev/input/by-id/"
    "usb-Microsoft_Controller_3032373130303438363334333033"
    "-event-joystick"
)

AXIS_THRESHOLD_PERCENT = 0.08
MIN_EMIT_INTERVAL = 0.35
RETRY_INTERVAL = 3

last_emit = 0.0
last_connection_error = None

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)


def send_wakeup(reason: str) -> None:
    global last_emit

    now = time.monotonic()
    if now - last_emit < MIN_EMIT_INTERVAL:
        return

    last_emit = now
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    env = os.environ.copy()
    env.setdefault("YDOTOOL_SOCKET", os.path.join(runtime_dir, ".ydotool_socket"))

    try:
        result = subprocess.run(
            ["/usr/bin/ydotool", "key", "143:1", "143:0"],
            env=env,
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        if result.returncode != 0:
            logging.warning(
                "Falha ao enviar KEY_WAKEUP (%s): %s",
                reason,
                result.stderr.strip(),
            )
    except (OSError, subprocess.SubprocessError) as error:
        logging.warning("Erro ao executar ydotool: %s", error)


def monitor_device() -> None:
    global last_connection_error

    device = evdev.InputDevice(DEVICE_PATH)
    try:
        if "xbox" not in device.name.casefold():
            raise RuntimeError(f"Dispositivo inesperado: {device.name}")

        if last_connection_error is not None:
            logging.info("Controle reconectado com sucesso.")
        last_connection_error = None

        logging.info("Monitorando controle: %s (%s)", device.name, device.path)

        axis_thresholds = {}
        axis_values = {}
        for code in device.capabilities().get(ecodes.EV_ABS, []):
            try:
                info = device.absinfo(code)
            except OSError:
                continue

            span = max(1, info.max - info.min)
            axis_thresholds[code] = max(
                1,
                int(span * AXIS_THRESHOLD_PERCENT),
                int(info.flat * 2),
            )
            axis_values[code] = info.value

        logging.info(
            "Monitoramento iniciado: %d eixos; limiar de %.0f%%.",
            len(axis_thresholds),
            AXIS_THRESHOLD_PERCENT * 100,
        )

        for event in device.read_loop():
            if event.type == ecodes.EV_KEY and event.value == 1:
                send_wakeup("botão")
            elif event.type == ecodes.EV_ABS:
                threshold = axis_thresholds.get(event.code)
                previous = axis_values.get(event.code)
                if threshold is None or previous is None:
                    continue
                if abs(event.value - previous) >= threshold:
                    axis_values[event.code] = event.value
                    send_wakeup("eixo")
    finally:
        device.close()


def main() -> None:
    global last_connection_error

    while True:
        try:
            monitor_device()
            last_connection_error = None
        except (OSError, RuntimeError) as error:
            message = str(error)
            if message != last_connection_error:
                logging.warning(
                    "Controle indisponível: %s. Nova tentativa em %d segundos.",
                    message,
                    RETRY_INTERVAL,
                )
            last_connection_error = message
        time.sleep(RETRY_INTERVAL)


if __name__ == "__main__":
    main()
