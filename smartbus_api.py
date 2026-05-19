"""
â•”â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•—
â•‘              ðŸšŒ SMARTBUS API â€” FICHIER UNIQUE                    â•‘
â•‘         Backend complet FastAPI + PostgreSQL + WebSocket         â•‘
â• â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•£
â•‘  INSTALLATION :                                                  â•‘
â•‘    pip install fastapi uvicorn[standard] sqlalchemy asyncpg      â•‘
â•‘                psycopg2-binary python-jose[cryptography]         â•‘
â•‘                passlib[bcrypt] pydantic[email] pydantic-settings â•‘
â•‘                geopy websockets python-multipart                 â•‘
â•‘                                                                  â•‘
â•‘  BASE DE DONNÃ‰ES PostgreSQL :                                    â•‘
â•‘    CREATE USER smartbus WITH PASSWORD 'smartbus123';             â•‘
â•‘    CREATE DATABASE smartbus_db OWNER smartbus;                   â•‘
â•‘                                                                  â•‘
â•‘  LANCEMENT :                                                     â•‘
â•‘    python smartbus_api.py                                        â•‘
â•‘                                                                  â•‘
â•‘  DOCS : http://localhost:8000/docs                               â•‘
â•‘  WS   : ws://localhost:8000/ws/buses/live                        â•‘
â•šâ•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
"""

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# CONFIGURATION
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

DATABASE_URL       = "postgresql+asyncpg://smartbus:smartbus123@localhost:5432/smartbus_db"
SECRET_KEY         = "smartbus-super-secret-key-changez-moi-en-prod!!"
ALGORITHM          = "HS256"
TOKEN_EXPIRE_MIN   = 60
SIM_INTERVAL_SEC   = 5
RETARD_SEUIL_MIN   = 10      # ETA > X min â†’ bus considÃ©rÃ© en retard

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# IMPORTS
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

import asyncio
import enum
import json
import logging
import math
import os
import random
import re
from contextlib import asynccontextmanager
from datetime import datetime, timedelta
from typing import Any, Optional

import uvicorn
from fastapi import (
    APIRouter, Depends, FastAPI, HTTPException, Query,
    WebSocket, WebSocketDisconnect, status,
)
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from geopy.distance import geodesic
from jose import JWTError, jwt
from passlib.context import CryptContext
from pydantic import BaseModel, EmailStr, Field, field_validator
from sqlalchemy import (
    JSON, Boolean, DateTime, Enum as SAEnum, Float,
    ForeignKey, Integer, String, func, select,
)
from sqlalchemy.ext.asyncio import (
    AsyncSession, async_sessionmaker, create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, relationship, selectinload

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
)
logger = logging.getLogger("smartbus")

DATABASE_URL = os.getenv("DATABASE_URL", DATABASE_URL)
SECRET_KEY = os.getenv("SECRET_KEY", SECRET_KEY)
ALGORITHM = os.getenv("ALGORITHM", ALGORITHM)
TOKEN_EXPIRE_MIN = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", str(TOKEN_EXPIRE_MIN)))
SIM_INTERVAL_SEC = int(os.getenv("BUS_UPDATE_INTERVAL_SECONDS", str(SIM_INTERVAL_SEC)))
RETARD_SEUIL_MIN = int(os.getenv("RETARD_SEUIL_MINUTES", str(RETARD_SEUIL_MIN)))
SIMULATE_BUSES = os.getenv("SIMULATE_BUSES", "true").lower() in {"1", "true", "yes", "on"}

BUS_NUMBER_PATTERN = re.compile(r"^L\d{1,2}-\d{3}$")
MOROCCO_LAT_RANGE = (27.0, 36.5)
MOROCCO_LON_RANGE = (-13.5, -0.5)

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# DATABASE
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

engine = create_async_engine(DATABASE_URL, echo=False, pool_size=10, max_overflow=20)
AsyncSessionLocal = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


async def get_db():
    async with AsyncSessionLocal() as session:
        try:
            yield session
            await session.commit()
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# MODÃˆLES SQLAlchemy
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class BusStatutEnum(str, enum.Enum):
    actif       = "actif"
    maintenance = "maintenance"
    panne       = "panne"


class Route(Base):
    __tablename__ = "routes"
    id:          Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    nom:         Mapped[str] = mapped_column(String(100), nullable=False)
    origine:     Mapped[str] = mapped_column(String(200), nullable=False)
    destination: Mapped[str] = mapped_column(String(200), nullable=False)

    buses: Mapped[list["Bus"]]  = relationship("Bus",  back_populates="route")
    stops: Mapped[list["Stop"]] = relationship("Stop", back_populates="route", order_by="Stop.ordre")


class Bus(Base):
    __tablename__ = "buses"
    id:       Mapped[int]               = mapped_column(Integer, primary_key=True, index=True)
    numero:   Mapped[str]               = mapped_column(String(20), unique=True, nullable=False)
    capacite: Mapped[int]               = mapped_column(Integer, default=50)
    statut:   Mapped[BusStatutEnum]     = mapped_column(SAEnum(BusStatutEnum), default=BusStatutEnum.actif)
    route_id: Mapped[Optional[int]]     = mapped_column(Integer, ForeignKey("routes.id"), nullable=True)

    route:     Mapped[Optional["Route"]]       = relationship("Route", back_populates="buses")
    positions: Mapped[list["BusPosition"]]     = relationship("BusPosition", back_populates="bus")
    etas:      Mapped[list["ETA"]]             = relationship("ETA", back_populates="bus")


class BusPosition(Base):
    __tablename__ = "bus_positions"
    id:        Mapped[int]      = mapped_column(Integer, primary_key=True, index=True)
    bus_id:    Mapped[int]      = mapped_column(Integer, ForeignKey("buses.id"), nullable=False)
    latitude:  Mapped[float]    = mapped_column(Float, nullable=False)
    longitude: Mapped[float]    = mapped_column(Float, nullable=False)
    vitesse:   Mapped[float]    = mapped_column(Float, default=0.0)
    timestamp: Mapped[datetime] = mapped_column(DateTime, default=func.now())

    bus: Mapped["Bus"] = relationship("Bus", back_populates="positions")


class Stop(Base):
    __tablename__ = "stops"
    id:        Mapped[int]   = mapped_column(Integer, primary_key=True, index=True)
    nom:       Mapped[str]   = mapped_column(String(200), nullable=False)
    latitude:  Mapped[float] = mapped_column(Float, nullable=False)
    longitude: Mapped[float] = mapped_column(Float, nullable=False)
    route_id:  Mapped[int]   = mapped_column(Integer, ForeignKey("routes.id"), nullable=False)
    ordre:     Mapped[int]   = mapped_column(Integer, nullable=False)

    route: Mapped["Route"]  = relationship("Route", back_populates="stops")
    etas:  Mapped[list["ETA"]] = relationship("ETA", back_populates="stop")


class ETA(Base):
    __tablename__ = "etas"
    id:                    Mapped[int]      = mapped_column(Integer, primary_key=True, index=True)
    bus_id:                Mapped[int]      = mapped_column(Integer, ForeignKey("buses.id"), nullable=False)
    stop_id:               Mapped[int]      = mapped_column(Integer, ForeignKey("stops.id"), nullable=False)
    temps_arrivee_estime:  Mapped[int]      = mapped_column(Integer, nullable=False)
    updated_at:            Mapped[datetime] = mapped_column(DateTime, default=func.now(), onupdate=func.now())

    bus:  Mapped["Bus"]  = relationship("Bus",  back_populates="etas")
    stop: Mapped["Stop"] = relationship("Stop", back_populates="etas")


class User(Base):
    __tablename__ = "users"
    id:              Mapped[int]           = mapped_column(Integer, primary_key=True, index=True)
    nom:             Mapped[str]           = mapped_column(String(100), nullable=False)
    email:           Mapped[str]           = mapped_column(String(200), unique=True, nullable=False)
    hashed_password: Mapped[str]           = mapped_column(String(255), nullable=False)
    favoris:         Mapped[Optional[Any]] = mapped_column(JSON, default=dict)
    is_active:       Mapped[bool]          = mapped_column(Boolean, default=True)
    created_at:      Mapped[datetime]      = mapped_column(DateTime, default=func.now())


async def init_db():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# SCHEMAS Pydantic
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class RouteOut(BaseModel):
    id: int; nom: str; origine: str; destination: str
    class Config: from_attributes = True


def validate_morocco_latitude(value: float) -> float:
    if not (MOROCCO_LAT_RANGE[0] <= value <= MOROCCO_LAT_RANGE[1]):
        raise ValueError("Latitude hors zone attendue pour le Maroc")
    return value


def validate_morocco_longitude(value: float) -> float:
    if not (MOROCCO_LON_RANGE[0] <= value <= MOROCCO_LON_RANGE[1]):
        raise ValueError("Longitude hors zone attendue pour le Maroc")
    return value


def validate_bus_number(value: str) -> str:
    value = value.strip().upper()
    if not BUS_NUMBER_PATTERN.fullmatch(value):
        raise ValueError("Le numero de bus doit respecter le format L1-001")
    return value

class StopOut(BaseModel):
    id: int; nom: str; latitude: float; longitude: float
    route_id: int; ordre: int; route: Optional[RouteOut] = None
    class Config: from_attributes = True

class BusPositionOut(BaseModel):
    id: int; bus_id: int; latitude: float; longitude: float
    vitesse: float; timestamp: datetime
    class Config: from_attributes = True

class BusOut(BaseModel):
    id: int; numero: str; capacite: int
    statut: BusStatutEnum; route_id: Optional[int] = None
    route: Optional[RouteOut] = None
    position_actuelle: Optional[BusPositionOut] = None
    class Config: from_attributes = True

class BusLive(BaseModel):
    id: int; numero: str; statut: BusStatutEnum; route_id: Optional[int]
    latitude: Optional[float]; longitude: Optional[float]
    vitesse: Optional[float]; timestamp: Optional[datetime]

class BusCreate(BaseModel):
    numero: str; capacite: int = 50
    statut: BusStatutEnum = BusStatutEnum.actif
    route_id: Optional[int] = None

    @field_validator("numero")
    @classmethod
    def validate_numero(cls, value: str) -> str:
        return validate_bus_number(value)

    @field_validator("capacite")
    @classmethod
    def validate_capacite(cls, value: int) -> int:
        if not 10 <= value <= 120:
            raise ValueError("La capacite doit etre comprise entre 10 et 120 places")
        return value

class RouteCreate(BaseModel):
    nom: str; origine: str; destination: str

    @field_validator("nom", "origine", "destination")
    @classmethod
    def validate_text_fields(cls, value: str) -> str:
        value = value.strip()
        if len(value) < 2:
            raise ValueError("Ce champ doit contenir au moins 2 caracteres")
        return value

class RouteDetail(RouteOut):
    stops: list[StopOut] = []

class StopCreate(BaseModel):
    nom: str; latitude: float; longitude: float; route_id: int; ordre: int

    @field_validator("nom")
    @classmethod
    def validate_stop_name(cls, value: str) -> str:
        value = value.strip()
        if len(value) < 2:
            raise ValueError("Le nom de l'arret est trop court")
        return value

    @field_validator("latitude")
    @classmethod
    def validate_latitude(cls, value: float) -> float:
        return validate_morocco_latitude(value)

    @field_validator("longitude")
    @classmethod
    def validate_longitude(cls, value: float) -> float:
        return validate_morocco_longitude(value)

    @field_validator("ordre")
    @classmethod
    def validate_order(cls, value: int) -> int:
        if value < 1:
            raise ValueError("L'ordre de l'arret doit etre superieur a 0")
        return value

class UserOut(BaseModel):
    id: int; nom: str; email: str; favoris: Optional[Any] = None
    class Config: from_attributes = True

class UserCreate(BaseModel):
    nom: str; email: EmailStr; password: str = Field(..., min_length=6)

class UserLogin(BaseModel):
    email: EmailStr; password: str

class Token(BaseModel):
    access_token: str; token_type: str = "bearer"; user: UserOut


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# SÃ‰CURITÃ‰ JWT
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
security    = HTTPBearer()


def verify_password(plain: str, hashed: str) -> bool:
    return pwd_context.verify(plain, hashed)


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def create_token(data: dict) -> str:
    payload = {**data, "exp": datetime.utcnow() + timedelta(minutes=TOKEN_EXPIRE_MIN)}
    return jwt.encode(payload, SECRET_KEY, algorithm=ALGORITHM)


async def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: AsyncSession = Depends(get_db),
) -> User:
    try:
        payload = jwt.decode(credentials.credentials, SECRET_KEY, algorithms=[ALGORITHM])
        user_id = int(payload.get("sub", 0))
    except (JWTError, ValueError):
        raise HTTPException(status_code=401, detail="Token invalide ou expirÃ©")

    result = await db.execute(select(User).where(User.id == user_id))
    user = result.scalar_one_or_none()
    if not user:
        raise HTTPException(status_code=401, detail="Utilisateur introuvable")
    return user


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# SERVICES â€” ETA & GÃ‰OGRAPHIE
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

def calc_distance_km(lat1, lon1, lat2, lon2) -> float:
    return geodesic((lat1, lon1), (lat2, lon2)).kilometers


def calc_eta_minutes(bus_lat, bus_lon, stop_lat, stop_lon, vitesse_kmh) -> int:
    dist = calc_distance_km(bus_lat, bus_lon, stop_lat, stop_lon)
    v    = max(vitesse_kmh, 5.0)
    return max(1, round((dist / v) * 60))


def interpolate(lat1, lon1, lat2, lon2, f) -> tuple[float, float]:
    f = max(0.0, min(1.0, f))
    return lat1 + (lat2 - lat1) * f, lon1 + (lon2 - lon1) * f


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# WEBSOCKET MANAGER
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class DateTimeEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, datetime):
            return obj.isoformat()
        return super().default(obj)


class WsManager:
    def __init__(self):
        self._connections: set[WebSocket] = set()

    async def connect(self, ws: WebSocket):
        await ws.accept()
        self._connections.add(ws)
        logger.info("WS connectÃ© â€” total: %d", len(self._connections))

    def disconnect(self, ws: WebSocket):
        self._connections.discard(ws)

    async def broadcast(self, data: dict):
        msg  = json.dumps(data, cls=DateTimeEncoder)
        dead = set()
        for ws in self._connections:
            try:
                await ws.send_text(msg)
            except Exception:
                dead.add(ws)
        for ws in dead:
            self.disconnect(ws)

    async def send(self, ws: WebSocket, data: dict):
        await ws.send_text(json.dumps(data, cls=DateTimeEncoder))


ws_manager = WsManager()


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# SIMULATION DES BUS
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

_bus_state: dict[int, dict] = {}


async def simulation_tick():
    async with AsyncSessionLocal() as db:
        result = await db.execute(
            select(Bus)
            .where(Bus.statut == BusStatutEnum.actif)
            .options(selectinload(Bus.route).selectinload(Route.stops))
        )
        buses = result.scalars().all()

        for bus in buses:
            if not bus.route or not bus.route.stops:
                continue
            stops = sorted(bus.route.stops, key=lambda s: s.ordre)
            if len(stops) < 2:
                continue

            if bus.id not in _bus_state:
                _bus_state[bus.id] = {
                    "idx": 0, "fraction": random.uniform(0, 1),
                    "dir": 1, "speed": random.uniform(20, 50),
                }

            state = _bus_state[bus.id]
            idx, direction = state["idx"], state["dir"]
            next_idx = idx + direction

            if next_idx >= len(stops):
                direction = -1; next_idx = idx - 1
            elif next_idx < 0:
                direction = 1;  next_idx = idx + 1
            state["dir"] = direction

            speed = max(10, min(60, state["speed"] + random.uniform(-5, 5)))
            state["speed"] = speed
            state["fraction"] = min(1.0, state["fraction"] + random.uniform(0.03, 0.12))

            if state["fraction"] >= 1.0:
                state["idx"] = next_idx
                state["fraction"] = 0.0

            s_a, s_b = stops[idx], stops[next_idx]
            lat, lon  = interpolate(s_a.latitude, s_a.longitude,
                                    s_b.latitude, s_b.longitude, state["fraction"])

            db.add(BusPosition(
                bus_id=bus.id, latitude=lat, longitude=lon,
                vitesse=round(speed, 1), timestamp=datetime.utcnow(),
            ))

            for stop in stops:
                eta_min = calc_eta_minutes(lat, lon, stop.latitude, stop.longitude, speed)
                ex = await db.execute(select(ETA).where(ETA.bus_id == bus.id, ETA.stop_id == stop.id))
                row = ex.scalar_one_or_none()
                if row:
                    row.temps_arrivee_estime = eta_min
                    row.updated_at = datetime.utcnow()
                else:
                    db.add(ETA(bus_id=bus.id, stop_id=stop.id, temps_arrivee_estime=eta_min))

        await db.commit()


async def run_simulation():
    logger.info("ðŸšŒ Simulation dÃ©marrÃ©e (intervalle=%ds)", SIM_INTERVAL_SEC)
    while True:
        try:
            await simulation_tick()
        except Exception as e:
            logger.error("Erreur simulation: %s", e)
        await asyncio.sleep(SIM_INTERVAL_SEC)


async def run_broadcast():
    while True:
        try:
            if ws_manager._connections:
                async with AsyncSessionLocal() as db:
                    result = await db.execute(
                        select(Bus).where(Bus.statut == BusStatutEnum.actif)
                        .options(selectinload(Bus.positions))
                    )
                    buses = result.scalars().all()
                    positions = []
                    for bus in buses:
                        if bus.positions:
                            p = max(bus.positions, key=lambda x: x.timestamp)
                            positions.append({
                                "bus_id": bus.id, "numero": bus.numero,
                                "route_id": bus.route_id,
                                "latitude": p.latitude, "longitude": p.longitude,
                                "vitesse": p.vitesse, "timestamp": p.timestamp,
                            })
                    await ws_manager.broadcast({
                        "type": "positions_update",
                        "data": positions,
                        "count": len(positions),
                    })
        except Exception as e:
            logger.error("Erreur WS broadcast: %s", e)
        await asyncio.sleep(SIM_INTERVAL_SEC)


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# SEED â€” DONNEES INITIALES (Beni Mellal)
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

SEED_DATA = [
    {
        "nom": "Ligne 1 - Centre-ville / Gare Routiere", "origine": "Place de la Liberte", "destination": "Gare Routiere",
        "stops": [
            {"nom": "Place de la Liberte",    "lat": 32.3372, "lon": -6.3497, "ordre": 1},
            {"nom": "Boulevard Mohammed V",   "lat": 32.3364, "lon": -6.3458, "ordre": 2},
            {"nom": "Hopital Regional",       "lat": 32.3348, "lon": -6.3405, "ordre": 3},
            {"nom": "Quartier Administratif", "lat": 32.3327, "lon": -6.3344, "ordre": 4},
            {"nom": "Faculte des Sciences",   "lat": 32.3309, "lon": -6.3288, "ordre": 5},
            {"nom": "Gare Routiere",          "lat": 32.3288, "lon": -6.3224, "ordre": 6},
        ],
        "buses": [{"numero": "L1-001", "cap": 60}, {"numero": "L1-002", "cap": 60}, {"numero": "L1-003", "cap": 45}],
    },
    {
        "nom": "Ligne 2 - Kasbah / Ain Asserdoun", "origine": "Kasbah Ras El Ain", "destination": "Ain Asserdoun",
        "stops": [
            {"nom": "Kasbah Ras El Ain",    "lat": 32.3394, "lon": -6.3608, "ordre": 1},
            {"nom": "Jardin Ain Asserdoun", "lat": 32.3415, "lon": -6.3573, "ordre": 2},
            {"nom": "Complexe Culturel",    "lat": 32.3430, "lon": -6.3521, "ordre": 3},
            {"nom": "Bel Air",              "lat": 32.3446, "lon": -6.3470, "ordre": 4},
            {"nom": "Ain Asserdoun",        "lat": 32.3463, "lon": -6.3416, "ordre": 5},
        ],
        "buses": [{"numero": "L2-001", "cap": 50}, {"numero": "L2-002", "cap": 50}],
    },
    {
        "nom": "Ligne 3 - Ouled Hamdane / Souk Sebt", "origine": "Ouled Hamdane", "destination": "Souk Sebt Interchange",
        "stops": [
            {"nom": "Ouled Hamdane",         "lat": 32.3204, "lon": -6.3705, "ordre": 1},
            {"nom": "Hay Salam",             "lat": 32.3246, "lon": -6.3627, "ordre": 2},
            {"nom": "Marche Municipal",      "lat": 32.3297, "lon": -6.3552, "ordre": 3},
            {"nom": "Avenue Hassan II",      "lat": 32.3340, "lon": -6.3488, "ordre": 4},
            {"nom": "Souk Sebt Interchange", "lat": 32.3386, "lon": -6.3425, "ordre": 5},
        ],
        "buses": [{"numero": "L3-001", "cap": 55}, {"numero": "L3-002", "cap": 55}],
    },
    {
        "nom": "Ligne 4 - Zone Industrielle / Facultes", "origine": "Zone Industrielle", "destination": "Campus Universitaire",
        "stops": [
            {"nom": "Zone Industrielle",    "lat": 32.3232, "lon": -6.3328, "ordre": 1},
            {"nom": "Hay El Atlas",         "lat": 32.3269, "lon": -6.3294, "ordre": 2},
            {"nom": "ENCG Beni Mellal",     "lat": 32.3311, "lon": -6.3259, "ordre": 3},
            {"nom": "Campus Universitaire", "lat": 32.3342, "lon": -6.3218, "ordre": 4},
        ],
        "buses": [{"numero": "L4-001", "cap": 40}],
    },
]

USERS_SEED = [
    {"nom": "Ahmed Alami",   "email": "ahmed@smartbus.ma",  "pwd": "password123"},
    {"nom": "Fatima Zahra",  "email": "fatima@smartbus.ma", "pwd": "password123"},
    {"nom": "Admin SmartBus","email": "admin@smartbus.ma",  "pwd": "admin1234"},
]


async def seed_if_empty():
    async with AsyncSessionLocal() as db:
        existing = await db.execute(select(Route))
        if existing.scalars().first():
            logger.info("Base dÃ©jÃ  peuplÃ©e â€” seed ignorÃ©")
            return

        logger.info("ðŸŒ± Seed de la base de donnÃ©es...")
        for rd in SEED_DATA:
            route = Route(nom=rd["nom"], origine=rd["origine"], destination=rd["destination"])
            db.add(route)
            await db.flush()

            for s in rd["stops"]:
                db.add(Stop(nom=s["nom"], latitude=s["lat"], longitude=s["lon"],
                            route_id=route.id, ordre=s["ordre"]))

            for b in rd["buses"]:
                statut = random.choices(
                    [BusStatutEnum.actif, BusStatutEnum.maintenance, BusStatutEnum.panne],
                    weights=[0.80, 0.15, 0.05]
                )[0]
                bus = Bus(numero=b["numero"], capacite=b["cap"], statut=statut, route_id=route.id)
                db.add(bus)
                await db.flush()
                first = rd["stops"][0]
                db.add(BusPosition(
                    bus_id=bus.id,
                    latitude=first["lat"]  + random.uniform(-0.002, 0.002),
                    longitude=first["lon"] + random.uniform(-0.002, 0.002),
                    vitesse=random.uniform(0, 40) if statut == BusStatutEnum.actif else 0,
                    timestamp=datetime.utcnow(),
                ))

        for u in USERS_SEED:
            db.add(User(nom=u["nom"], email=u["email"],
                        hashed_password=hash_password(u["pwd"]),
                        favoris={"stops": [], "routes": []}))

        await db.commit()
        logger.info("âœ… Seed terminÃ© â€” 4 routes, 20 arrÃªts, 8 bus, 3 utilisateurs")
        logger.info("   ðŸ“§ ahmed@smartbus.ma / password123")
        logger.info("   ðŸ“§ admin@smartbus.ma  / admin1234")


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” AUTHENTIFICATION
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

auth_router = APIRouter(prefix="/auth", tags=["ðŸ” Authentification"])


@auth_router.post("/register", response_model=Token, status_code=201, summary="Inscription")
async def register(payload: UserCreate, db: AsyncSession = Depends(get_db)):
    existing = await db.execute(select(User).where(User.email == payload.email))
    if existing.scalar_one_or_none():
        raise HTTPException(400, "Email dÃ©jÃ  utilisÃ©")
    user = User(nom=payload.nom, email=payload.email,
                hashed_password=hash_password(payload.password),
                favoris={"stops": [], "routes": []})
    db.add(user)
    await db.flush()
    await db.refresh(user)
    return Token(access_token=create_token({"sub": str(user.id)}),
                 user=UserOut.model_validate(user))


@auth_router.post("/login", response_model=Token, summary="Connexion")
async def login(payload: UserLogin, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(User).where(User.email == payload.email))
    user = result.scalar_one_or_none()
    if not user or not verify_password(payload.password, user.hashed_password):
        raise HTTPException(401, "Email ou mot de passe incorrect")
    if not user.is_active:
        raise HTTPException(403, "Compte dÃ©sactivÃ©")
    return Token(access_token=create_token({"sub": str(user.id)}),
                 user=UserOut.model_validate(user))


@auth_router.get("/me", response_model=UserOut, summary="Mon profil")
async def get_me(current_user: User = Depends(get_current_user)):
    return current_user


@auth_router.post("/me/favoris", response_model=UserOut, summary="Ajouter un favori")
async def add_favori(
    stop_id: Optional[int] = None, route_id: Optional[int] = None,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    fav = current_user.favoris or {"stops": [], "routes": []}
    if stop_id and stop_id not in fav.get("stops", []):
        fav.setdefault("stops", []).append(stop_id)
    if route_id and route_id not in fav.get("routes", []):
        fav.setdefault("routes", []).append(route_id)
    current_user.favoris = fav
    await db.flush()
    await db.refresh(current_user)
    return current_user


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” BUS
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

buses_router = APIRouter(prefix="/buses", tags=["ðŸšŒ Bus"])


def _latest_pos(bus: Bus) -> Optional[BusPosition]:
    return max(bus.positions, key=lambda p: p.timestamp) if bus.positions else None


@buses_router.get("", response_model=list[BusOut], summary="Liste de tous les bus")
async def get_buses(
    statut: Optional[BusStatutEnum] = Query(None),
    route_id: Optional[int] = Query(None),
    db: AsyncSession = Depends(get_db),
):
    q = select(Bus).options(selectinload(Bus.route), selectinload(Bus.positions))
    if statut:   q = q.where(Bus.statut == statut)
    if route_id: q = q.where(Bus.route_id == route_id)
    result = await db.execute(q)
    buses  = result.scalars().all()
    return [BusOut.model_validate({
        "id": b.id, "numero": b.numero, "capacite": b.capacite,
        "statut": b.statut, "route_id": b.route_id, "route": b.route,
        "position_actuelle": _latest_pos(b),
    }) for b in buses]


@buses_router.get("/live", response_model=list[BusLive], summary="Positions en temps rÃ©el")
async def get_live(db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Bus).where(Bus.statut == BusStatutEnum.actif)
        .options(selectinload(Bus.positions))
    )
    buses = result.scalars().all()
    live  = []
    for b in buses:
        p = _latest_pos(b)
        live.append(BusLive(
            id=b.id, numero=b.numero, statut=b.statut, route_id=b.route_id,
            latitude=p.latitude if p else None, longitude=p.longitude if p else None,
            vitesse=p.vitesse if p else None,   timestamp=p.timestamp if p else None,
        ))
    return live


@buses_router.get("/{bus_id}", response_model=BusOut, summary="DÃ©tails d'un bus")
async def get_bus(bus_id: int, db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Bus).where(Bus.id == bus_id)
        .options(selectinload(Bus.route), selectinload(Bus.positions))
    )
    bus = result.scalar_one_or_none()
    if not bus: raise HTTPException(404, "Bus introuvable")
    return BusOut.model_validate({
        "id": bus.id, "numero": bus.numero, "capacite": bus.capacite,
        "statut": bus.statut, "route_id": bus.route_id, "route": bus.route,
        "position_actuelle": _latest_pos(bus),
    })


@buses_router.get("/{bus_id}/historique", summary="Historique des positions (bonus)")
async def get_bus_history(bus_id: int, limit: int = Query(50, le=500), db: AsyncSession = Depends(get_db)):
    bus_r = await db.execute(select(Bus).where(Bus.id == bus_id))
    if not bus_r.scalar_one_or_none(): raise HTTPException(404, "Bus introuvable")
    pos_r = await db.execute(
        select(BusPosition).where(BusPosition.bus_id == bus_id)
        .order_by(BusPosition.timestamp.desc()).limit(limit)
    )
    positions = pos_r.scalars().all()
    return {"bus_id": bus_id, "count": len(positions),
            "positions": [{"latitude": p.latitude, "longitude": p.longitude,
                           "vitesse": p.vitesse, "timestamp": p.timestamp} for p in positions]}


@buses_router.post("", response_model=BusOut, status_code=201, summary="CrÃ©er un bus")
async def create_bus(payload: BusCreate, db: AsyncSession = Depends(get_db),
                     _=Depends(get_current_user)):
    bus = Bus(**payload.model_dump())
    db.add(bus); await db.flush(); await db.refresh(bus)
    return BusOut.model_validate({"id": bus.id, "numero": bus.numero, "capacite": bus.capacite,
                                   "statut": bus.statut, "route_id": bus.route_id,
                                   "route": None, "position_actuelle": None})


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” ARRÃŠTS
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

stops_router = APIRouter(prefix="/stops", tags=["ðŸ›‘ ArrÃªts"])


@stops_router.get("", response_model=list[StopOut], summary="Liste des arrÃªts")
async def get_stops(route_id: Optional[int] = Query(None), db: AsyncSession = Depends(get_db)):
    q = select(Stop).options(selectinload(Stop.route)).order_by(Stop.route_id, Stop.ordre)
    if route_id: q = q.where(Stop.route_id == route_id)
    result = await db.execute(q)
    return result.scalars().all()


@stops_router.get("/{stop_id}", response_model=StopOut, summary="DÃ©tails d'un arrÃªt")
async def get_stop(stop_id: int, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(Stop).where(Stop.id == stop_id).options(selectinload(Stop.route)))
    stop = result.scalar_one_or_none()
    if not stop: raise HTTPException(404, "ArrÃªt introuvable")
    return stop


@stops_router.post("", response_model=StopOut, status_code=201, summary="CrÃ©er un arrÃªt")
async def create_stop(payload: StopCreate, db: AsyncSession = Depends(get_db), _=Depends(get_current_user)):
    stop = Stop(**payload.model_dump())
    db.add(stop); await db.flush(); await db.refresh(stop)
    return stop


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” ETA
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

eta_router = APIRouter(prefix="/eta", tags=["â±ï¸ ETA"])


@eta_router.get("/{stop_id}", summary="ETA pour un arrÃªt donnÃ©")
async def get_eta(stop_id: int, db: AsyncSession = Depends(get_db)):
    stop_r = await db.execute(select(Stop).where(Stop.id == stop_id).options(selectinload(Stop.route)))
    stop = stop_r.scalar_one_or_none()
    if not stop: raise HTTPException(404, "ArrÃªt introuvable")

    eta_r = await db.execute(
        select(ETA).where(ETA.stop_id == stop_id)
        .options(selectinload(ETA.bus).selectinload(Bus.route))
        .order_by(ETA.temps_arrivee_estime)
    )
    etas = eta_r.scalars().all()

    data = [
        {"eta_id": e.id, "bus_id": e.bus_id,
         "bus_numero": e.bus.numero if e.bus else None,
         "route_id": e.bus.route_id if e.bus else None,
         "route_nom": e.bus.route.nom if e.bus and e.bus.route else None,
         "temps_arrivee_estime_minutes": e.temps_arrivee_estime,
         "en_retard": e.temps_arrivee_estime > RETARD_SEUIL_MIN,
         "updated_at": e.updated_at}
        for e in etas
        if e.bus and e.bus.statut == BusStatutEnum.actif
    ]
    return {"stop_id": stop_id, "stop_nom": stop.nom,
            "route_nom": stop.route.nom if stop.route else None,
            "bus_count": len(data), "etas": data}


@eta_router.get("", summary="Tous les ETAs")
async def get_all_etas(db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(ETA).options(selectinload(ETA.bus), selectinload(ETA.stop))
        .order_by(ETA.stop_id, ETA.temps_arrivee_estime).limit(200)
    )
    return [{"bus_id": e.bus_id, "bus_numero": e.bus.numero if e.bus else None,
             "stop_id": e.stop_id, "stop_nom": e.stop.nom if e.stop else None,
             "temps_arrivee_estime_minutes": e.temps_arrivee_estime,
             "en_retard": e.temps_arrivee_estime > RETARD_SEUIL_MIN,
             "updated_at": e.updated_at}
            for e in result.scalars().all()]


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” ROUTES
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

routes_router = APIRouter(prefix="/routes", tags=["ðŸ›£ï¸ Routes"])


@routes_router.get("", response_model=list[RouteOut], summary="Liste des lignes")
async def get_routes(db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(Route))
    return result.scalars().all()


@routes_router.get("/{route_id}", response_model=RouteDetail, summary="DÃ©tails d'une ligne avec arrÃªts")
async def get_route(route_id: int, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(Route).where(Route.id == route_id).options(selectinload(Route.stops)))
    route = result.scalar_one_or_none()
    if not route: raise HTTPException(404, "Route introuvable")
    return route


@routes_router.post("", response_model=RouteOut, status_code=201, summary="CrÃ©er une ligne")
async def create_route(payload: RouteCreate, db: AsyncSession = Depends(get_db), _=Depends(get_current_user)):
    route = Route(**payload.model_dump())
    db.add(route); await db.flush(); await db.refresh(route)
    return route


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# ENDPOINTS â€” RECHERCHE
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

search_router = APIRouter(tags=["ðŸ” Recherche"])


@search_router.get("/search", summary="Recherche d'itinÃ©raire")
async def search(
    from_: str = Query(..., alias="from", description="Lieu de dÃ©part"),
    to: str    = Query(...,               description="Lieu d'arrivÃ©e"),
    db: AsyncSession = Depends(get_db),
):
    dep_r = await db.execute(select(Stop).where(Stop.nom.ilike(f"%{from_}%")).options(selectinload(Stop.route)).limit(10))
    arr_r = await db.execute(select(Stop).where(Stop.nom.ilike(f"%{to}%")).options(selectinload(Stop.route)).limit(10))
    stops_dep = dep_r.scalars().all()
    stops_arr = arr_r.scalars().all()

    if not stops_dep: raise HTTPException(404, f"Aucun arrÃªt trouvÃ© pour '{from_}'")
    if not stops_arr: raise HTTPException(404, f"Aucun arrÃªt trouvÃ© pour '{to}'")

    routes_dep = {s.route_id for s in stops_dep}
    routes_arr = {s.route_id for s in stops_arr}
    directes   = routes_dep & routes_arr

    all_ids = directes or (routes_dep | routes_arr)
    r_result = await db.execute(select(Route).where(Route.id.in_(all_ids)))
    routes   = r_result.scalars().all()

    return {
        "from": from_, "to": to,
        "trajet_direct": len(directes) > 0,
        "routes": [{"id": r.id, "nom": r.nom, "origine": r.origine, "destination": r.destination} for r in routes],
        "temps_estime_minutes": 5 * 3,
        "correspondances": ["Trajet direct disponible"] if directes else [f"Correspondance nÃ©cessaire entre '{from_}' et '{to}'"],
        "stops_depart":  [{"id": s.id, "nom": s.nom, "latitude": s.latitude, "longitude": s.longitude} for s in stops_dep[:3]],
        "stops_arrivee": [{"id": s.id, "nom": s.nom, "latitude": s.latitude, "longitude": s.longitude} for s in stops_arr[:3]],
    }


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# WEBSOCKET
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

ws_router = APIRouter(tags=["ðŸ”„ WebSocket"])


@ws_router.websocket("/ws/buses/live")
async def ws_live(websocket: WebSocket):
    """
    WebSocket temps rÃ©el â€” positions de tous les bus actifs.
    URL : ws://localhost:8000/ws/buses/live

    Format reÃ§u :
    { "type": "positions_update", "data": [...], "count": N }

    Envoyez "ping" pour recevoir un "pong" (keep-alive).
    """
    await ws_manager.connect(websocket)
    try:
        while True:
            data = await websocket.receive_text()
            if data == "ping":
                await ws_manager.send(websocket, {"type": "pong"})
    except WebSocketDisconnect:
        ws_manager.disconnect(websocket)


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# APPLICATION FASTAPI
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("ðŸšŒ SmartBus API â€” DÃ©marrage...")
    await init_db()
    await seed_if_empty()

    tasks = [asyncio.create_task(run_broadcast())]
    if SIMULATE_BUSES:
        tasks.append(asyncio.create_task(run_simulation()))
    logger.info("âœ… PrÃªt â€” http://localhost:8000/docs")
    yield

    for t in tasks:
        t.cancel()
    logger.info("ðŸ›‘ SmartBus arrÃªtÃ©")


app = FastAPI(
    title="ðŸšŒ SmartBus API",
    description="""
Backend RESTful pour l'application mobile **SmartBus**.

## DÃ©marrage rapide
1. CrÃ©er la base PostgreSQL :
   ```sql
   CREATE USER smartbus WITH PASSWORD 'smartbus123';
   CREATE DATABASE smartbus_db OWNER smartbus;
   ```
2. Lancer : `python smartbus_api.py`
3. Docs Swagger : **http://localhost:8000/docs**

## WebSocket â€” Positions temps rÃ©el
Connectez-vous Ã  `ws://localhost:8000/ws/buses/live`

## Authentification
```
Authorization: Bearer <token>
```
Obtenez votre token via `POST /auth/login`

## Comptes de test (crÃ©Ã©s automatiquement)
| Email | Mot de passe |
|---|---|
| ahmed@smartbus.ma | password123 |
| admin@smartbus.ma | admin1234 |
    """,
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

for router in [auth_router, buses_router, stops_router, eta_router, routes_router, search_router, ws_router]:
    app.include_router(router)


@app.get("/", tags=["Health"])
async def root():
    return {"app": "SmartBus API", "version": "1.0.0", "docs": "/docs", "status": "running"}


@app.get("/health", tags=["Health"])
async def health():
    return {"status": "healthy"}


@app.exception_handler(404)
async def not_found(req, exc):
    return JSONResponse(404, {"detail": "Ressource introuvable"})


@app.exception_handler(500)
async def server_error(req, exc):
    logger.error("Erreur 500 : %s", exc)
    return JSONResponse(500, {"detail": "Erreur interne du serveur"})


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# POINT D'ENTRÃ‰E
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

if __name__ == "__main__":
    print("""
â•”â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•—
â•‘              ðŸšŒ SMARTBUS API                             â•‘
â• â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•£
â•‘  Docs Swagger : http://localhost:8000/docs               â•‘
â•‘  ReDoc        : http://localhost:8000/redoc              â•‘
â•‘  WebSocket    : ws://localhost:8000/ws/buses/live        â•‘
â•‘  Health       : http://localhost:8000/health             â•‘
â•šâ•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
    """)
    uvicorn.run("smartbus_api:app", host="0.0.0.0", port=8000, reload=True)
