from contextlib import contextmanager
from datetime import timedelta
import json
import logging
import pika
from psycopg2.extras import Json
from progress.core.model import Failure, canonical, uid
from .codec import decode, KINDS

LOG = logging.getLogger(__name__)
QUEUE = "progress-service.events"
DELIVERY = "progress-service.delivery"
FAILED = "progress-service.failed"

class Broker:
    def __init__(self, settings):
        self.settings = settings

    @contextmanager
    def connection(self):
        s = self.settings
        connection = pika.BlockingConnection(pika.ConnectionParameters(
            host=s.broker_host, port=s.broker_port, virtual_host=s.broker_vhost,
            credentials=pika.PlainCredentials(s.broker_user, s.broker_password),
            connection_attempts=1, socket_timeout=3, stack_timeout=6,
            blocked_connection_timeout=5, heartbeat=30))
        try:
            yield connection
        finally:
            if connection.is_open:
                connection.close()

    def publish(self, event):
        with self.connection() as connection:
            channel = connection.channel()
            channel.exchange_declare(self.settings.broker_exchange, "topic", durable=True)
            channel.confirm_delivery()
            channel.basic_publish(self.settings.broker_exchange, event["eventType"],
                canonical(event).encode("utf-8"), mandatory=True,
                properties=pika.BasicProperties(content_type="application/json", content_encoding="UTF-8",
                                                delivery_mode=2, message_id=event["eventId"], type=event["eventType"]))

class Outbox:
    def __init__(self, database, broker, clock):
        self.database, self.broker, self.clock = database, broker, clock

    def publish_one(self):
        with self.database.connection() as conn, conn.cursor() as cur:
            cur.execute("""SELECT * FROM progress_outbox WHERE published_at IS NULL AND next_attempt_at<=%s
                ORDER BY occurred_at,event_id LIMIT 1 FOR UPDATE SKIP LOCKED""", (self.clock(),))
            row = cur.fetchone()
            if row is None:
                return False
            event = {"eventId": str(row["event_id"]), "eventType": row["event_type"], "version": 1,
                     "source": "progress-service", "occurredAt": row["occurred_at"].isoformat(), "data": row["data"]}
            try:
                self.broker.publish(event)
            except Exception as error:
                delay = min(300, 2 ** min(row["attempts"] + 1, 9))
                cur.execute("UPDATE progress_outbox SET attempts=attempts+1,next_attempt_at=%s WHERE event_id=%s",
                            (self.clock() + timedelta(seconds=delay), row["event_id"]))
                LOG.warning("Outbox event %s deferred: %s", row["event_id"], type(error).__name__)
            else:
                cur.execute("UPDATE progress_outbox SET published_at=%s WHERE event_id=%s", (self.clock(), row["event_id"]))
            return True

    def run(self, stop):
        while not stop.is_set():
            try:
                for _ in range(10):
                    if stop.is_set() or not self.publish_one():
                        break
            except Exception as error:
                LOG.warning("Outbox cycle deferred: %s", type(error).__name__)
            stop.wait(1)

class Consumer:
    def __init__(self, broker, service):
        self.broker, self.service = broker, service

    def topology(self, channel):
        channel.exchange_declare(self.broker.settings.broker_exchange, "topic", durable=True)
        channel.exchange_declare(DELIVERY, "direct", durable=True)
        channel.exchange_declare(FAILED, "direct", durable=True)
        channel.queue_declare(QUEUE, durable=True)
        channel.queue_bind(QUEUE, DELIVERY, "work")
        for kind in KINDS:
            channel.queue_bind(QUEUE, self.broker.settings.broker_exchange, kind)
        channel.queue_declare(FAILED, durable=True)
        channel.queue_bind(FAILED, FAILED, "failed")
        for i, delay in enumerate((1000, 5000, 15000), 1):
            queue = f"{QUEUE}.retry.{i}"
            channel.queue_declare(queue, durable=True, arguments={"x-message-ttl": delay,
                "x-dead-letter-exchange": DELIVERY, "x-dead-letter-routing-key": "work"})
            channel.queue_bind(queue, DELIVERY, f"retry.{i}")
        channel.confirm_delivery()

    def process(self, channel, method, properties, body):
        event_id = "unparsed"
        try:
            event_id = uid(properties.message_id)
        except Failure:
            pass
        try:
            event = decode(body)
            event_id = event.event_id
            if method.exchange != DELIVERY and method.routing_key != event.event_type:
                raise Failure(400, "Clave de enrutamiento incompatible")
            self.service.consume(event)
        except Exception as error:
            headers = dict(properties.headers or {})
            count = headers.get("progress-retry-count", 0)
            count = min(3, max(0, count)) if type(count) is int else 0
            permanent = isinstance(error, Failure) and error.status < 500
            exchange, key = (FAILED, "failed") if permanent or count >= 3 else (DELIVERY, f"retry.{count+1}")
            headers["progress-retry-count"] = count + 1
            headers["progress-failure"] = str(error) if isinstance(error, Failure) else type(error).__name__
            channel.basic_publish(exchange, key, body, mandatory=True,
                properties=pika.BasicProperties(content_type="application/json", content_encoding="UTF-8", delivery_mode=2,
                    message_id=properties.message_id, type=properties.type, headers=headers))
            LOG.warning("Event %s routed to %s: %s", event_id, key, type(error).__name__)
        # Commit or confirmed routing to retry/failure has completed before the original ack.
        channel.basic_ack(method.delivery_tag)

    def run(self, stop):
        while not stop.is_set():
            try:
                with self.broker.connection() as connection:
                    channel = connection.channel()
                    self.topology(channel)
                    while not stop.is_set():
                        for _ in range(20):
                            method, props, body = channel.basic_get(QUEUE, auto_ack=False)
                            if method is None:
                                break
                            self.process(channel, method, props, body)
                        connection.process_data_events(time_limit=0)
                        stop.wait(1)
            except Exception as error:
                LOG.warning("Consumer cycle deferred: %s", type(error).__name__)
                stop.wait(1)
