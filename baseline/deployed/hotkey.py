"""Watch the configured Recalbox button chord without taking exclusive input."""
import ctypes as c
import subprocess
import xml.etree.ElementTree as ET


class GUID(c.Structure):
    _fields_ = [('bytes', c.c_ubyte * 16)]


def mappings(path):
    result = {}
    for device in ET.parse(path).getroot().findall("inputConfig[@type='joystick']"):
        hotkey = device.find("input[@name='hotkey'][@type='button']")
        start = device.find("input[@name='start'][@type='button']")
        guid = device.get('deviceGUID')
        if guid and hotkey is not None and start is not None:
            buttons = int(hotkey.attrib['id']), int(start.attrib['id'])
            if min(buttons) >= 0 and buttons[0] != buttons[1]:
                result[guid.lower()] = buttons
    return result


def watch(game, config, log):
    try:
        buttons = mappings(config)
        sdl = c.CDLL('libSDL2-2.0.so.0')
        signatures = {
            'SDL_JoystickGetDeviceGUID': (GUID, [c.c_int]),
            'SDL_JoystickGetDeviceInstanceID': (c.c_int, [c.c_int]),
            'SDL_JoystickOpen': (c.c_void_p, [c.c_int]),
            'SDL_JoystickClose': (None, [c.c_void_p]),
            'SDL_JoystickGetButton': (c.c_uint8, [c.c_void_p, c.c_int]),
        }
        for name, (result, args) in signatures.items():
            function = getattr(sdl, name)
            function.restype, function.argtypes = result, args
        if sdl.SDL_Init(0x200) != 0:
            raise RuntimeError('SDL2 joystick initialization failed')
    except (OSError, RuntimeError, ET.ParseError, ValueError, KeyError) as error:
        print(f'Recalbox exit chord unavailable: {error}', file=log)
        return game.wait()

    pads = {}
    armed = set()
    try:
        while True:
            try:
                return game.wait(timeout=0.04)
            except subprocess.TimeoutExpired:
                pass
            sdl.SDL_JoystickUpdate()
            present = set()
            for index in range(sdl.SDL_NumJoysticks()):
                guid = bytes(sdl.SDL_JoystickGetDeviceGUID(index).bytes).hex()
                if guid not in buttons:
                    continue
                instance = sdl.SDL_JoystickGetDeviceInstanceID(index)
                present.add(instance)
                if instance not in pads:
                    pad = sdl.SDL_JoystickOpen(index)
                    if not pad:
                        continue
                    pads[instance] = pad
                pad = pads[instance]
                held = all(sdl.SDL_JoystickGetButton(pad, button) for button in buttons[guid])
                if not held:
                    armed.add(instance)
                elif instance in armed:
                    print('Recalbox Hotkey + Start pressed', file=log)
                    game.terminate()
                    return game.wait()
            for instance in pads.keys() - present:
                sdl.SDL_JoystickClose(pads.pop(instance))
                armed.discard(instance)
    finally:
        for pad in pads.values():
            sdl.SDL_JoystickClose(pad)
        sdl.SDL_Quit()
