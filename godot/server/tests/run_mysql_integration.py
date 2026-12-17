#!/usr/bin/env python3
"""Real MySQL integration test. Runs a private socket-only disposable database.

MYSQL_BIN_DIR must contain MySQL 8+ mysqld/mysql binaries. No production database
is contacted. Retains the isolated work directory for debugging.
"""
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[3]
SERVER = ROOT / "godot/server"
BINS = Path(os.environ["MYSQL_BIN_DIR"]).resolve()
WORK = ROOT / "work"
WORK.mkdir(exist_ok=True)
TEST = Path(os.environ["MYSQL_TEST_DIRECTORY"]).resolve() if os.environ.get("MYSQL_TEST_DIRECTORY") else Path(tempfile.mkdtemp(prefix="mysql-auth-", dir=WORK))
DATA = TEST / "data"
SOCKET = TEST / "mysql.sock"
LOG = TEST / "mysql.log"
process = None


def mysql(sql):
    return subprocess.run([str(BINS / "mysql"), "--no-defaults", "--protocol=SOCKET",
                           "--socket=" + str(SOCKET), "-uroot", "--batch"],
                          input=sql, text=True, capture_output=True, check=True).stdout


def start():
    global process
    log = LOG.open("a")
    process = subprocess.Popen([str(BINS / "mysqld"), "--no-defaults",
                                "--basedir=" + str(BINS.parent), "--datadir=" + str(DATA),
                                "--socket=" + str(SOCKET), "--skip-networking", "--mysqlx=0",
                                "--pid-file=" + str(TEST / "pid"),
                                "--innodb-redo-log-capacity=16M", "--innodb-buffer-pool-size=32M"],
                               stdout=log, stderr=log)
    log.close()
    for _ in range(300):
        if process.poll() is not None:
            raise RuntimeError("Isolated MySQL failed to start: " + str(LOG))
        try:
            mysql("SELECT 1;")
            return
        except subprocess.CalledProcessError:
            time.sleep(.1)
    raise RuntimeError("MySQL readiness timeout: " + str(LOG))


def stop():
    global process
    if process is not None and process.poll() is None:
        process.terminate()
        process.wait(timeout=30)
    process = None


def godot(script, env):
    result = subprocess.run(["godot", "--headless", "--path", str(SERVER), "--script", script],
                            env=env, text=True, capture_output=True, timeout=120)
    if result.returncode or "SCRIPT ERROR" in result.stderr or "FAIL:" in result.stderr:
        raise RuntimeError(result.stdout + result.stderr)
    print(result.stdout.strip())


def http_flow(env):
    project=TEST/'server-project'
    shutil.copytree(SERVER,project,ignore=shutil.ignore_patterns('.godot','__pycache__'),dirs_exist_ok=True)
    shutil.copytree(ROOT/'godot/shared',project/'shared',dirs_exist_ok=True)
    with socket.socket() as probe:
        probe.bind(('127.0.0.1',0)); port=probe.getsockname()[1]
    server_env=dict(env,DATA_DIR=str(TEST),HTTP_PORT=str(port),PORT=str(port+1),AUTH_IMPORT_JSON='0')
    def launch():
        logfile=(TEST/'http.log').open('a')
        app=subprocess.Popen(['godot','--headless','--path',str(project)],env=server_env,stdout=logfile,stderr=logfile)
        logfile.close()
        for _ in range(100):
            if app.poll() is not None: raise RuntimeError('HTTP server failed: '+str(TEST/'http.log'))
            try:
                with socket.create_connection(('127.0.0.1',port),timeout=.1): return app
            except OSError: time.sleep(.1)
        app.terminate(); app.wait(); raise RuntimeError('HTTP readiness timeout')
    def request(path,body=None,token=None):
        headers={'Content-Type':'application/json'}
        if token: headers['Authorization']='Bearer '+token
        req=urllib.request.Request(f'http://127.0.0.1:{port}'+path,
            data=json.dumps(body).encode() if body is not None else None,headers=headers)
        try:
            with urllib.request.urlopen(req,timeout=45) as reply: return reply.status,json.load(reply)
        except urllib.error.HTTPError as exc: return exc.code,json.load(exc)
    app=launch()
    try:
        code,result=request('/v1/auth/register',{'username':'http_user','password':'Test-password-123'})
        assert code==200 and result['ok'],(code,result)
        token=result['token']
        code,result=request('/v1/profile',{'status':'Testing','bio':'Persisted over HTTP','privacy':'friends'},token)
        assert code==200 and result['profile']['bio']=='Persisted over HTTP',(code,result)
        code,result=request('/v1/activity/posts',{'body':'Persisted in MySQL','visibility':'friends'},token)
        assert code==200,(code,result)
        code,result=request('/v1/avatars/select',{'avatar_id':'female-mage'},token)
        assert code==200,(code,result)
        app.terminate(); app.wait(timeout=15); app=launch()
        code,result=request('/v1/auth/session',{},token)
        assert code==200 and result['account']['username']=='http_user',(code,result)
        code,result=request('/v1/profile',token=token)
        assert code==200 and result['profile']['bio']=='Persisted over HTTP',(code,result)
        code,result=request('/v1/activity/feed?filter=all',token=token)
        assert code==200 and result['activities'][0]['body']=='Persisted in MySQL',(code,result)
        code,result=request('/v1/avatars/profile?username=http_user',token=token)
        assert code==200 and result['avatar']['id']=='female-mage',(code,result)
        assert not (TEST/'modules/activity-center/feed.json').exists()
        assert not (TEST/'modules/profile-avatars/avatars.json').exists()
        print('PASS: MySQL-backed activity and avatar modules survive restart without local JSON fallback')
        code,result=request('/v1/auth/logout',{},token)
        assert code==200,(code,result)
        code,result=request('/v1/auth/session',{},token)
        assert code==401,(code,result)
        print('PASS: real HTTP registration, profile persistence, server restart, session restore and logout')
    finally:
        if app.poll() is None: app.terminate(); app.wait(timeout=15)
    # This directory is a disposable source copy created solely by this runner.
    shutil.rmtree(project/'storage')
    result=subprocess.run(['godot','--headless','--path',str(project),'--script','tests/storage_optional_test.gd'],
        env=server_env,text=True,capture_output=True,timeout=30)
    if result.returncode or 'SCRIPT ERROR' in result.stderr or 'FAIL:' in result.stderr:
        raise RuntimeError(result.stdout+result.stderr)
    print(result.stdout.strip())


try:
    if not DATA.exists():
        subprocess.run([str(BINS / "mysqld"), "--no-defaults", "--initialize-insecure",
                        "--basedir=" + str(BINS.parent), "--datadir=" + str(DATA),
                        "--innodb-redo-log-capacity=16M", "--innodb-buffer-pool-size=32M"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    start()
    password = secrets.token_hex(24)
    mysql("DROP DATABASE IF EXISTS ironclad_test; CREATE DATABASE ironclad_test; USE ironclad_test;\n" +
          '\n'.join(path.read_text() for path in sorted((SERVER/'storage/mysql/migrations').glob('*.sql'))))
    mysql(f"DROP USER IF EXISTS 'ironclad_test'@'localhost'; CREATE USER 'ironclad_test'@'localhost' IDENTIFIED BY '{password}'; "
          "GRANT SELECT,INSERT,UPDATE,DELETE,EXECUTE ON ironclad_test.* TO 'ironclad_test'@'localhost';")
    config = TEST / "client.cnf"
    config.touch(mode=0o600)
    config.write_text(f"[client]\nuser=ironclad_test\npassword={password}\nsocket={SOCKET}\n"
                      "protocol=SOCKET\ndatabase=ironclad_test\n")
    env = dict(os.environ, MYSQL_CLIENT=str(BINS / "mysql"), MYSQL_DEFAULTS_FILE=str(config),
               AUTH_TEST_DIR=str(TEST), AUTH_TEST_PHASE="write")
    godot("tests/mysql_repository_test.gd", env)
    dump=subprocess.run([str(BINS/'mysqldump'),'--no-defaults','--protocol=SOCKET',
        '--socket='+str(SOCKET),'-uroot','--routines','--no-tablespaces','--set-gtid-purged=OFF','ironclad_test'],
        check=True,capture_output=True,text=True).stdout
    stop()
    start()
    env["AUTH_TEST_PHASE"] = "restart"
    godot("tests/mysql_repository_test.gd", env)
    mysql('DROP DATABASE ironclad_test; CREATE DATABASE ironclad_test; USE ironclad_test;\n'+dump)
    godot("tests/mysql_repository_test.gd", env)
    print('PASS: database dump and restore preserves accounts')
    # Explicit import preserves the source file; no implicit reset on migration.
    mysql("USE ironclad_test; DELETE FROM ironclad_auth_accounts; UPDATE ironclad_auth_state SET revision=0 WHERE id=1;")
    fixture = {"legacy": {"username": "legacy", "user_id": "101-6789", "password": "hash",
                           "status": "", "bio": "Imported", "friends": [], "requests": [], "characters": []}}
    (TEST / "accounts.json").write_text(json.dumps(fixture))
    env.update(AUTH_STORAGE="mysql", AUTH_TEST_PHASE="import")
    godot("tests/mysql_import_test.gd", env)
    http_flow(env)
    stop()
    env["AUTH_TEST_PHASE"] = "outage"
    godot("tests/mysql_import_test.gd", env)
    print("PASS: MySQL transactions, constraints, revision conflicts, restart, import, outage")
    print("Isolated test artifacts: " + str(TEST))
finally:
    stop()
