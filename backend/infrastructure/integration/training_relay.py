"""Publish Training outbox records during local integration until issue #5 is available."""
import os
import time

import pika
import psycopg2


def publish_pending(db, channel, exchange):
    with db, db.cursor() as cursor:
        cursor.execute("""
            SELECT event_id, event_type, payload FROM training_outbox
            WHERE published_at IS NULL ORDER BY occurred_at, event_id
            LIMIT 1 FOR UPDATE SKIP LOCKED
        """)
        event = cursor.fetchone()
        if not event:
            return False
        event_id, event_type, payload = event
        channel.basic_publish(
            exchange, event_type, payload.encode("utf-8"), mandatory=True,
            properties=pika.BasicProperties(
                content_type="application/json", content_encoding="utf-8",
                delivery_mode=2, message_id=event_id, type=event_type,
            ),
        )
        cursor.execute("UPDATE training_outbox SET published_at=now() WHERE event_id=%s", (event_id,))
        return True


def run():
    exchange = os.environ["RABBITMQ_EXCHANGE"]
    credentials = pika.PlainCredentials(os.environ["RABBITMQ_USER"], os.environ["RABBITMQ_PASSWORD"])
    parameters = pika.ConnectionParameters(
        host="rabbitmq", virtual_host=os.environ["RABBITMQ_VHOST"],
        credentials=credentials, heartbeat=30, blocked_connection_timeout=5, socket_timeout=5,
    )
    while True:
        db = None
        connection = None
        try:
            db = psycopg2.connect(os.environ["TRAINING_RELAY_DATABASE_URL"], connect_timeout=3)
            connection = pika.BlockingConnection(parameters)
            channel = connection.channel()
            channel.exchange_declare(exchange, exchange_type="topic", durable=True)
            channel.confirm_delivery()
            while True:
                if not publish_pending(db, channel, exchange):
                    connection.sleep(0.5)
        except (psycopg2.Error, pika.exceptions.AMQPError, OSError) as error:
            # Driver details can include connection credentials. Report only the class.
            print(f"Entrega pendiente, se reintentará: {type(error).__name__}", flush=True)
            time.sleep(3)
        finally:
            if connection and connection.is_open:
                connection.close()
            if db:
                db.close()


if __name__ == "__main__":
    run()
