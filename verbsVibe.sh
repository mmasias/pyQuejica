#!/bin/bash
# Lleva verbsVibe.txt al indicador de carga de Vibe (la CLI de Mistral).
#
# Vibe no tiene un setting equivalente a spinnerVerbs: sus frases estan
# compiladas en vibe-rs. Se parchea la funcion que las elige
# (vibe_rs::ui::loading::easter_eggs::hatch), que sustituye las etiquetas
# "Thinking" y "Generating" por una frase de una tabla el 10% de las veces.
# Con el parche lo hace siempre y la tabla es verbsVibe.txt.
#
# Solo escribe si el binario no lleva ya la lista actual. Pensado para
# ejecutarse como hook session_start de Vibe (lo registra installVibe.sh);
# tambien puede ejecutarse a mano. El cambio se ve en el siguiente arranque.
#
# Uso: verbsVibe.sh [--status | --restore]
#   VIBE_RS=/ruta/vibe-rs  actua sobre ese binario en lugar del instalado
set -euo pipefail

SCRIPT_DIR=$(dirname "$(realpath "$0")")

python3 - "$SCRIPT_DIR" "$@" <<'EOF'
import base64, hashlib, json, os, re, shutil, struct, subprocess, sys, tempfile
from pathlib import Path

VERSION_PARCHE = 1
MAGIA = b'pyQuejica-vibe\0\1'
PAGINA = 0x1000
PT_LOAD, PT_NOTE, PF_R = 1, 4, 4
PHDR = struct.Struct('<IIQQQQQQ')
SHDR = struct.Struct('<IIQQQQIIQQ')
SIM = struct.Struct('<IBBHQQ')

# Sustituto de hatch(rdi=&modo, rsi=&rng, rdx=etiqueta, rcx=longitud), que
# devuelve la frase en rax:rdx, o rax=0 para dejar la etiqueta como esta:
#   si modo != 1 (reproduccion de sesiones grabadas) -> 0
#   si etiqueta no es "Thinking" ni "Generating"     -> 0
#   rng = xorshift64(rng);  i = rng % N;  tabla[i] = (desplazamiento, longitud)
CODIGO = bytes.fromhex(
    '48833f0175764883f908741f4883f90a756a48b847656e6572617469483902755b'
    '66817a086e677553eb0f48b85468696e6b696e674839027542488b064889c148c1'
    'e10d4831c84889c148c1e9074831c84889c148c1e1114831c848890631d2b91111'
    '111148f7f14c8d0522222222418b04d0418b54d0044c01c0c331c0c3')
POS_N = CODIGO.index(b'\x11' * 4)
POS_TABLA = CODIGO.index(b'\x22' * 4)


class Error(Exception):
    pass


def localizar():
    if os.environ.get('VIBE_RS'):
        return Path(os.environ['VIBE_RS']).resolve()
    candidatos = [shutil.which('vibe'), Path.home() / '.local/bin/vibe']
    for lanzador in filter(None, candidatos):
        entorno = Path(lanzador).resolve().parent.parent
        for binario in entorno.glob('lib/python*/site-packages/vibe/_bin/vibe-rs'):
            return binario
    raise Error('no se encuentra vibe-rs; ¿esta Vibe instalado?')


def leer(f, pos, n):
    f.seek(pos)
    datos = f.read(n)
    if len(datos) != n:
        raise Error('binario truncado')
    return datos


def leer_marca(f):
    """Datos del parche anotados al final del fichero, o None si no lo hay."""
    fin = f.seek(0, os.SEEK_END)
    cola = len(MAGIA) + 8
    if fin < cola:
        return None
    datos = leer(f, fin - cola, cola)
    if datos[8:] != MAGIA:
        return None
    n = struct.unpack('<Q', datos[:8])[0]
    return json.loads(leer(f, fin - cola - n, n))


def deshacer(f, marca):
    for pos, original in marca['originales']:
        f.seek(pos)
        f.write(base64.b64decode(original))
    f.truncate(marca['tamano'])


def localizar_hatch(f, cab):
    """(direccion virtual, tamano) de hatch segun la tabla de simbolos."""
    shoff, = struct.unpack_from('<Q', cab, 0x28)
    shnum, = struct.unpack_from('<H', cab, 0x3c)
    if not shoff or not shnum:
        raise Error('el binario no tiene tabla de secciones')
    secciones = list(SHDR.iter_unpack(leer(f, shoff, shnum * SHDR.size)))
    for sec in secciones:
        if sec[1] == 2:  # SHT_SYMTAB
            simbolos = leer(f, sec[4], sec[5])
            nombres = leer(f, secciones[sec[6]][4], secciones[sec[6]][5])
            break
    else:
        raise Error('el binario no tiene tabla de simbolos')
    halladas = set()
    for m in re.finditer(rb'\0([^\0]*7loading11easter_eggs5hatch)\0', nombres):
        for nombre, info, _, _, valor, tam in SIM.iter_unpack(simbolos):
            if nombre == m.start(1) and info & 0xf == 2:  # STT_FUNC
                halladas.add((valor, tam))
    if len(halladas) != 1:
        raise Error(f'se esperaba una funcion hatch y hay {len(halladas)}')
    return halladas.pop()


def comprobar_hatch(cuerpo):
    """El sustituto depende de los registros que usa la version analizada
    (3.2.9). Si el codigo no tiene esas huellas, mejor no tocar nada."""
    huellas = {
        'modo en rdi': b'\x48\x8b\x07' in cuerpo[:32],
        'rng en rsi': b'\x48\x89\xf3' in cuerpo[:64],
        'longitud en rcx': b'\x48\x83\xf9\x08' in cuerpo[:64],
        'etiqueta en rdx': b'\x48\x33\x02' in cuerpo[:96],
        'etiqueta Thinking': b'Thinking' in cuerpo,
        'etiqueta Generating': b'Generati' in cuerpo,
    }
    faltan = [n for n, ok in huellas.items() if not ok]
    if len(cuerpo) < len(CODIGO) or faltan:
        raise Error('la funcion hatch ha cambiado: ' + ', '.join(faltan or ['tamano']))


def aplicar(f, verbos, huella):
    cab = leer(f, 0, 64)
    if cab[:6] != b'\x7fELF\x02\x01' or struct.unpack_from('<H', cab, 18)[0] != 62:
        raise Error('solo se soportan binarios ELF x86-64 (Linux)')
    phoff, = struct.unpack_from('<Q', cab, 0x20)
    phnum, = struct.unpack_from('<H', cab, 0x38)
    segmentos = list(PHDR.iter_unpack(leer(f, phoff, phnum * PHDR.size)))
    cargas = [(i, s) for i, s in enumerate(segmentos) if s[0] == PT_LOAD]
    notas = [i for i, s in enumerate(segmentos) if s[0] == PT_NOTE]
    # El cargador exige los PT_LOAD en orden de direccion: el nuevo, que va
    # detras de todos, tiene que ocupar una entrada posterior a los demas
    if not notas or notas[-1] < cargas[-1][0]:
        raise Error('no hay una cabecera de segmento reutilizable')

    va, tam = localizar_hatch(f, cab)
    pos = next((va - s[3] + s[2] for _, s in cargas if s[3] <= va < s[3] + s[5]), None)
    if pos is None:
        raise Error('hatch esta fuera de los segmentos cargados')
    comprobar_hatch(leer(f, pos, tam))

    # Segmento nuevo: tabla de (desplazamiento, longitud) y textos detras
    textos = [v.encode() for v in verbos]
    tabla, desp = b'', len(textos) * 8
    for t in textos:
        tabla += struct.pack('<II', desp, len(t))
        desp += len(t)
    datos = tabla + b''.join(textos)

    tamano = f.seek(0, os.SEEK_END)
    pos_datos = -(-tamano // PAGINA) * PAGINA
    va_datos = -(-max(s[3] + s[6] for _, s in cargas) // PAGINA) * PAGINA

    codigo = bytearray(CODIGO)
    struct.pack_into('<I', codigo, POS_N, len(verbos))
    struct.pack_into('<i', codigo, POS_TABLA, va_datos - (va + POS_TABLA + 4))
    pos_ph = phoff + notas[-1] * PHDR.size
    segmento = PHDR.pack(PT_LOAD, PF_R, pos_datos, va_datos, va_datos,
                         len(datos), len(datos), PAGINA)

    originales = []
    for donde, nuevo in ((pos, bytes(codigo)), (pos_ph, segmento)):
        originales.append((donde, base64.b64encode(leer(f, donde, len(nuevo))).decode()))
        f.seek(donde)
        f.write(nuevo)
    marca = json.dumps({'huella': huella, 'tamano': tamano, 'verbos': len(verbos),
                        'originales': originales}).encode()
    f.seek(pos_datos)
    f.write(datos + marca + struct.pack('<Q', len(marca)) + MAGIA)


def es_el_publicado(binario, copia):
    """Compara con el hash de RECORD; None si no hay con que comparar."""
    for record in binario.parents[2].glob('mistral_vibe-*.dist-info/RECORD'):
        m = re.search(r'^vibe/_bin/vibe-rs,sha256=([^,]+),', record.read_text(), re.M)
        if m:
            with open(copia, 'rb') as f:
                real = hashlib.file_digest(f, 'sha256').digest()
            return base64.urlsafe_b64encode(real).rstrip(b'=').decode() == m[1]
    return None


def reemplazar(binario, cambio):
    """Aplica cambio(f) sobre una copia y la pone en el sitio del original.
    Nunca se escribe en el sitio: puede estar en ejecucion, o compartir
    inodo con la cache de uv."""
    fd, tmp = tempfile.mkstemp(prefix='.vibe-rs.', dir=binario.parent)
    os.close(fd)
    try:
        shutil.copy2(binario, tmp)
        with open(tmp, 'r+b') as f:
            cambio(f)
        prueba = subprocess.run([tmp, '--version'], capture_output=True, timeout=20,
                                stdin=subprocess.DEVNULL)
        if prueba.returncode != 0:
            raise Error('el binario modificado no arranca; no se instala')
        publicado = es_el_publicado(binario, tmp)
        os.replace(tmp, binario)
        return publicado
    finally:
        Path(tmp).unlink(missing_ok=True)


def main():
    fichero_verbos = Path(sys.argv[1]) / 'verbsVibe.txt'
    accion = sys.argv[2] if len(sys.argv) > 2 else ''
    if accion not in ('', '--status', '--restore'):
        raise Error(f'opcion desconocida: {accion}')

    binario = localizar()
    with open(binario, 'rb') as f:
        marca = leer_marca(f)

    if accion == '--restore':
        if not marca:
            print('vibe-rs no esta parcheado')
            return
        publicado = reemplazar(binario, lambda f: deshacer(f, marca))
        nota = {True: 'identico al publicado', False: 'AVISO: no coincide con el publicado',
                None: 'sin hash con que compararlo'}[publicado]
        print(f'vibe-rs restaurado ({nota})')
        return

    if not fichero_verbos.exists():
        return
    verbos = [l.strip() for l in fichero_verbos.read_text().splitlines() if l.strip()]
    if not verbos:
        raise Error('verbsVibe.txt esta vacio')
    huella = hashlib.sha256(
        '\n'.join([str(VERSION_PARCHE), CODIGO.hex(), *verbos]).encode()).hexdigest()
    al_dia = bool(marca) and marca['huella'] == huella

    if accion == '--status':
        print(binario)
        if not marca:
            print('sin parchear')
        else:
            print(f"parcheado con {marca['verbos']} verbos,",
                  'al dia' if al_dia else 'verbsVibe.txt ha cambiado')
        return

    if al_dia:
        return

    def cambio(f):
        if marca:
            deshacer(f, marca)
        aplicar(f, verbos, huella)

    reemplazar(binario, cambio)
    # stderr: Vibe interpreta el stdout de un hook session_start
    print(f'vibe-rs parcheado con {len(verbos)} verbos', file=sys.stderr)


try:
    main()
except (Error, OSError, subprocess.SubprocessError) as e:
    sys.exit(f'pyQuejica (Vibe): {e}')
EOF
