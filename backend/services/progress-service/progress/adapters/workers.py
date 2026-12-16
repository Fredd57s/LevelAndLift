from threading import Event, Thread
import logging
from .messaging import Broker, Consumer, Outbox

LOG = logging.getLogger(__name__)

class Workers:
    def __init__(self, settings, database, service, clock):
        self.stop = Event()
        self.threads = []
        broker = Broker(settings)
        if settings.messaging:
            self.threads += [Thread(target=Consumer(broker, service).run, args=(self.stop,), daemon=True, name="progress-consumer"),
                             Thread(target=Outbox(database, broker, clock).run, args=(self.stop,), daemon=True, name="progress-outbox")]
        if settings.daily:
            self.threads.append(Thread(target=self._daily, args=(database, service), daemon=True, name="progress-daily"))

    def _daily(self, database, service):
        while not self.stop.is_set():
            try:
                for user in database.users():
                    if self.stop.is_set():
                        break
                    try:
                        service.review(user)
                    except Exception as error:
                        LOG.warning("Daily review for %s deferred: %s", user, type(error).__name__)
            except Exception as error:
                LOG.warning("Daily cycle deferred: %s", type(error).__name__)
            self.stop.wait(60)

    def start(self):
        for thread in self.threads:
            thread.start()

    def close(self):
        self.stop.set()
        for thread in self.threads:
            thread.join(timeout=35)
        if any(thread.is_alive() for thread in self.threads):
            raise RuntimeError("Un trabajador no terminó; no cerrar sus conexiones en uso")
