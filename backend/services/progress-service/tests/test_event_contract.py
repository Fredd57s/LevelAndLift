import unittest,json
from pathlib import Path
from progress.adapters.codec import decode
from progress.adapters.topology import CONTRACT,retry_count
from progress.core.model import Failure
class EventContract(unittest.TestCase):
    def test_shared_vectors(self):
        vectors=json.loads(Path(__file__).with_name('event_contract_vectors.json').read_text(encoding='utf-8'))['vectors']
        for v in vectors:
            with self.subTest(v['name']):
                body=b' '*(CONTRACT['maxBodyBytes']+1) if v.get('oversized') else bytes.fromhex(v['hex']) if 'hex' in v else v['body'].encode()
                if v['valid']:self.assertEqual('training.completed',decode(body).event_type)
                else:
                    with self.assertRaises(Failure):decode(body)
    def test_bounded_retry_and_legacy_header(self):
        self.assertEqual(0,retry_count({'x-event-retry-count':999},'events','events'))
        self.assertEqual(2,retry_count({'progress-retry-count':2},'private','events'))
        self.assertEqual(3,retry_count({'x-event-retry-count':999},'private','events'))

    def test_commit_precedes_ack_and_lost_ack_does_not_republish(self):
        from types import SimpleNamespace
        from unittest.mock import Mock
        import pika
        from progress.adapters.messaging import Consumer
        root=json.loads(Path(__file__).with_name('event_contract_vectors.json').read_text(encoding='utf-8'))['vectors'][0]
        body=root['body'].encode();event=decode(body);order=[]
        broker=SimpleNamespace(settings=SimpleNamespace(broker_exchange='levelandlift.events'))
        service=SimpleNamespace(consume=lambda _:order.append('commit'))
        channel=Mock()
        def ack(_):order.append('ack');raise OSError('transport lost')
        channel.basic_ack.side_effect=ack
        with self.assertRaises(OSError):Consumer(broker,service).process(channel,SimpleNamespace(exchange='levelandlift.events',routing_key=event.event_type,delivery_tag=1),pika.BasicProperties(message_id=event.event_id,type=event.event_type),body)
        self.assertEqual(['commit','ack'],order);channel.basic_publish.assert_not_called()
