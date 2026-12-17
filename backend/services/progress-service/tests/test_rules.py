import unittest
from dataclasses import replace
from datetime import date, datetime, timedelta, timezone
from uuid import uuid4
from progress.core.model import ZONE, Failure, DaySnapshot, Session, canonical, stable, instant
from progress.core.rules import compliance, stagnation
from progress.core.service import ProgressService
from progress.adapters.codec import decode
from tests.helpers import USER, Memory, Training, payload, session, event, envelope

TODAY = date(2026,11,3)

class Rules(unittest.TestCase):
    def test_reference_java_all_sessions_and_neutral_pauses(self):
        history = [session(TODAY-timedelta(weeks=2)),session(TODAY-timedelta(weeks=1)),
                   session(TODAY-timedelta(days=6),"PAUSED"),session(TODAY),session(TODAY,"PENDING")]
        r = compliance(history,TODAY)
        self.assertEqual((2,2,0),(r.currentDays,r.currentWeeks,r.completedDaysThisWeek))
        history[-1] = session(TODAY)
        r = compliance(history,TODAY)
        self.assertEqual((3,3),(r.currentDays,r.currentWeeks))
        late = session(TODAY-timedelta(days=1))
        history.append(replace(late,completed_at=datetime(2026,11,3,17,tzinfo=timezone.utc)))
        r=compliance(history,TODAY)
        self.assertEqual((1,2),(r.currentDays,r.bestDays))

    def test_rest_weeks_and_cancelled_days_are_neutral(self):
        values=[session(TODAY-timedelta(weeks=4)),session(TODAY-timedelta(days=1),"CANCELLED"),session(TODAY)]
        r=compliance(values,TODAY)
        self.assertEqual((2,2),(r.currentDays,r.currentWeeks))

    def test_only_neutral_days_have_zero_planned_days(self):
        r=compliance([session(TODAY,"PAUSED"),session(TODAY,"CANCELLED")],TODAY)
        self.assertEqual((0,0,1),(r.currentDays,r.plannedDaysThisWeek,r.pausedSessionsThisWeek))

    def test_future_pending_does_not_destroy_existing_week_streak(self):
        values=[session(TODAY-timedelta(weeks=1)),session(TODAY),session(TODAY+timedelta(days=1),"PENDING")]
        r=compliance(values,TODAY)
        self.assertEqual((2,1,2),(r.currentDays,r.currentWeeks,r.plannedDaysThisWeek))

    def test_today_pending_is_not_a_missed_day_yet(self):
        r=compliance([session(TODAY-timedelta(days=1)),session(TODAY,"PENDING")],TODAY)
        self.assertEqual(1,r.currentDays)

    def test_past_unfinished_breaks_streak(self):
        r=compliance([session(TODAY-timedelta(days=2)),session(TODAY-timedelta(days=1),"PARTIAL"),session(TODAY)],TODAY)
        self.assertEqual((1,1),(r.currentDays,r.bestDays))

    def test_two_sessions_on_one_day_count_as_one(self):
        r=compliance([session(TODAY),session(TODAY)],TODAY)
        self.assertEqual((1,1,1),(r.currentDays,r.plannedDaysThisWeek,r.completedDaysThisWeek))

    def test_midnight_utc_is_not_midnight_guayaquil(self):
        s=replace(session(TODAY),completed_at=instant("2026-11-04T03:00:00Z"))
        self.assertTrue(s.on_time())
        self.assertFalse(replace(s,completed_at=instant("2026-11-04T05:00:00Z")).on_time())

    def test_rescheduled_count_matches_java_even_neutral_session(self):
        s=replace(session(TODAY,"PAUSED"),original_date=TODAY-timedelta(days=1))
        self.assertEqual(1,compliance([s],TODAY).rescheduledSessionsThisWeek)

    def history(self, weight=20):
        return [session(date(2026,10,26)-timedelta(weeks=i),weight=weight) for i in (1,2,3)]

    def test_reference_java_three_week_plateau(self):
        alerts=stagnation(self.history(),date(2026,11,1))
        self.assertEqual(["squat"],[a["exercise"] for a in alerts])
        self.assertEqual([600,600,600],[w["value"] for w in alerts[0]["weeks"]])

    def test_missing_calendar_week_is_not_stagnation(self):
        self.assertEqual([],stagnation(self.history()[:2],date(2026,11,1)))

    def test_current_week_does_not_fill_missing_previous_week(self):
        self.assertEqual([],stagnation(self.history()[:2]+[session(date(2026,10,27))],date(2026,11,1)))

    def test_incomplete_previous_week_blocks_false_plateau(self):
        history=self.history()+[session(date(2026,10,20),"PENDING")]
        self.assertEqual([],stagnation(history,date(2026,11,1)))

    def test_pause_or_cancellation_does_not_make_week_incomplete(self):
        history=self.history()+[session(date(2026,10,20),"PAUSED"),session(date(2026,10,21),"CANCELLED")]
        self.assertEqual(1,len(stagnation(history,date(2026,11,1))))

    def test_bodyweight_uses_repetitions_without_inventing_kg(self):
        alerts=stagnation(self.history(weight=0),date(2026,11,1))
        self.assertEqual("REPETITIONS",alerts[0]["metric"])
        self.assertEqual([30,30,30],[w["value"] for w in alerts[0]["weeks"]])

    def test_mixed_units_are_not_compared(self):
        history=self.history();history[0]=session(date(2026,10,19),weight=0)
        self.assertEqual([],stagnation(history,date(2026,11,1)))

    def test_improvement_above_two_percent_is_not_stagnation(self):
        history=self.history();history[0]=session(date(2026,10,19),weight=25)
        self.assertEqual([],stagnation(history,date(2026,11,1)))

    def test_decline_is_flagged_as_in_original_detector(self):
        history=self.history();history[0]=session(date(2026,10,19),weight=19)
        self.assertEqual(1,len(stagnation(history,date(2026,11,1))))

    def test_completed_exercise_eligibility_is_required(self):
        history=self.history();history[0]=replace(history[0],exercises=(replace(history[0].exercises[0],eligible=False),))
        self.assertEqual([],stagnation(history,date(2026,11,1)))

    def test_invalid_dates_nan_opaque_ids_and_boolean_revision_rejected(self):
        for changes in ({"revision":True},{"questId":"x"},{"scheduledDate":"2026-1-1"}):
            with self.subTest(changes=changes),self.assertRaises(Failure):
                Session.parse({**payload(TODAY),**changes},USER)
        with self.assertRaises(Failure):instant("2026-11-03T12:00:00")
        p=payload(TODAY,"COMPLETED");p["exercises"][0]["weightKg"]=float("nan")
        with self.assertRaises(Failure):Session.parse(p,USER)

    def test_explicit_unknown_original_date_is_preserved(self):
        s=Session.parse({**payload(TODAY),"originalScheduledDate":None},USER)
        self.assertIsNone(s.original_date)
        self.assertIsNone(Session.parse(s.wire(),USER).original_date)
        archived=Session.parse({**payload(None),"revision":0,"status":"COMPLETED","completedAt":None,"exercises":[]},USER)
        self.assertFalse(archived.on_time())
        self.assertIsNone(Session.parse(archived.wire(),USER).completed_at)

    def test_snapshot_cannot_override_declared_owner(self):
        with self.assertRaises(Failure):Session.parse({**payload(TODAY),"userId":str(uuid4())},USER)

    def test_invalid_version_source_and_nonfinite_json_are_rejected(self):
        for changes in ({"version":2},{"version":True},{"source":"auth-service"}):
            with self.subTest(changes=changes),self.assertRaises(Failure):
                decode(canonical({**envelope("training.scheduled",data=payload(TODAY)),**changes}).encode())
        with self.assertRaises(Failure):decode(b'{"version":NaN}')

class Projection(unittest.TestCase):
    def setUp(self):
        self.db,self.training=Memory(),Training()
        self.now=instant("2026-11-03T17:00:00Z")
        self.service=ProgressService(self.db.uow,self.training,lambda:self.now)
        self.p=payload(TODAY)
    def schedule(self):self.service.consume(event("training.scheduled",data=self.p))
    def missed(self):return [e for e in self.db.outbox.values() if e["eventType"]=="progress.missed"]
    def test_event_and_business_retry_do_not_change_projection_twice(self):
        e=event("training.scheduled",data=self.p);self.service.consume(e);original=len(self.db.outbox)
        self.service.consume(e);self.service.consume(event("training.scheduled",data=self.p))
        self.assertEqual(1,len(self.db.quests));self.assertEqual(original,len(self.db.outbox));self.assertEqual(2,len(self.db.inbox))
    def test_same_event_id_with_changed_payload_is_conflict(self):
        e=event("training.scheduled",data=self.p);self.service.consume(e)
        with self.assertRaises(Failure):self.service.consume(event("training.scheduled",data={**self.p,"title":"other"},event_id=e.event_id))
    def test_stale_revision_is_acknowledged_without_regression(self):
        self.schedule();new={**self.p,"revision":2,"scheduledDate":(TODAY+timedelta(days=1)).isoformat()}
        self.service.consume(event("training.rescheduled",data=new));self.schedule()
        self.assertEqual(TODAY+timedelta(days=1),self.db.quests[self.p["questId"]].scheduled_date)
    def test_same_revision_with_changed_content_is_rejected(self):
        self.schedule()
        with self.assertRaises(Failure):self.service.consume(event("training.scheduled",data={**self.p,"title":"changed"}))
    def test_revision_gap_uses_authoritative_snapshot(self):
        self.schedule();snapshot=Session.parse({**self.p,"revision":4,"status":"CANCELLED"},USER);self.training.quests[self.p["questId"]]=snapshot
        self.service.consume(event("training.rescheduled",data={**self.p,"revision":3}))
        self.assertEqual(snapshot,self.db.quests[self.p["questId"]])
    def test_unavailable_revision_snapshot_preserves_previous_projection(self):
        self.schedule()
        with self.assertRaises(Failure):self.service.consume(event("training.rescheduled",data={**self.p,"revision":3}))
        self.assertEqual(1,self.db.quests[self.p["questId"]].revision)
    def test_confirmed_day_miss_is_published_once(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday);self.schedule()
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,(self.db.quests[self.p["questId"]],))
        self.service.review(USER);self.service.review(USER);self.schedule()
        self.assertEqual(1,len(self.missed()))
        self.assertEqual(stable(f"progress.missed:{USER}:{yesterday}"),next(k for k,e in self.db.outbox.items() if e["eventType"]=="progress.missed"))
    def test_delayed_completion_event_is_reconciled_before_penalty(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday);self.schedule()
        done=Session.parse(payload(yesterday,"COMPLETED",revision=2,quest=self.p["questId"]),USER)
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,(done,))
        self.service.review(USER);self.assertEqual([],self.missed());self.assertEqual("COMPLETED",self.db.quests[done.quest_id].status)
    def test_paused_day_is_neutral(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday,"PAUSED");self.schedule()
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,(self.db.quests[self.p["questId"]],))
        self.service.review(USER);self.assertEqual([],self.missed())
    def test_cancelled_day_is_neutral(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday,"CANCELLED");self.schedule()
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,(self.db.quests[self.p["questId"]],))
        self.service.review(USER);self.assertEqual([],self.missed())
    def test_no_penalty_without_finalized_day_snapshot(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday);self.schedule()
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,False,())
        with self.assertRaises(Failure):self.service.review(USER)
        self.assertEqual([],self.missed());self.assertEqual(set(),self.db.reviewed)
    def test_midnight_grace_is_guayaquil_local_time(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday);self.schedule()
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,(self.db.quests[self.p["questId"]],))
        self.now=instant("2026-11-03T05:05:00Z");self.service.review(USER);self.assertEqual([],self.missed())
        self.now=instant("2026-11-03T05:10:00Z");self.service.review(USER);self.assertEqual(1,len(self.missed()))
    def test_rescheduled_away_day_becomes_rest(self):
        yesterday=TODAY-timedelta(days=1);self.p=payload(yesterday);self.schedule();qid=self.p["questId"]
        self.training.days[USER,yesterday]=DaySnapshot(USER,yesterday,True,())
        self.training.quests[qid]=Session.parse({**self.p,"scheduledDate":TODAY.isoformat()},USER)
        with self.assertRaises(Failure):self.service.review(USER)
        self.assertEqual(yesterday,self.db.quests[qid].scheduled_date)
        self.training.quests[qid]=Session.parse({**self.p,"revision":2,"scheduledDate":TODAY.isoformat()},USER)
        self.service.review(USER);self.assertEqual([],self.missed());self.assertEqual(TODAY,self.db.quests[qid].scheduled_date)
    def test_pause_resume_and_out_of_order_pause_do_not_revert_state(self):
        self.schedule();pid=str(uuid4());paused={"pauseId":pid,"start":TODAY.isoformat(),"end":None,"reason":"HEALTH","sessions":[{**self.p,"revision":2,"status":"PAUSED"}]}
        self.service.consume(event("training.paused",data=paused,at="2026-11-03T17:00:00Z"))
        resumed={"pauseId":pid,"resumedOn":TODAY.isoformat(),"sessions":[{**self.p,"revision":3,"status":"PENDING"}]}
        self.service.consume(event("training.resumed",data=resumed,at="2026-11-03T18:00:00Z"));self.service.consume(event("training.paused",data=paused,at="2026-11-03T17:00:00Z"))
        self.assertEqual("PENDING",self.db.quests[self.p["questId"]].status);self.assertEqual(TODAY.isoformat(),self.db.pause_rows[pid]["resumedOn"])
    def test_batch_error_rolls_back_pause_and_all_sessions(self):
        self.schedule();data={"pauseId":str(uuid4()),"start":TODAY.isoformat(),"reason":"HEALTH","sessions":[{**self.p,"revision":2,"status":"PAUSED"},{"questId":"bad","revision":1}]}
        with self.assertRaises(Failure):self.service.consume(event("training.paused",data=data))
        self.assertEqual({},self.db.pause_rows);self.assertEqual("PENDING",self.db.quests[self.p["questId"]].status)
    def test_monday_plateau_cannot_bypass_midnight_grace(self):
        self.now=instant("2026-11-02T05:05:00Z");week=date(2026,11,2)
        for i in (3,2,1):self.service.consume(event("training.completed",data=payload(week-timedelta(weeks=i),"COMPLETED")))
        for i in range(2,22):self.db.reviewed.add((USER,week-timedelta(days=i)))
        self.service.review(USER)
        self.assertEqual([], [e for e in self.db.outbox.values() if e["eventType"]=="progress.stagnated"])
        sunday=week-timedelta(days=1);self.training.days[USER,sunday]=DaySnapshot(USER,sunday,True,())
        self.now=instant("2026-11-02T05:10:00Z");self.service.review(USER)
        self.assertEqual(1,len([e for e in self.db.outbox.values() if e["eventType"]=="progress.stagnated"]))

    def test_live_session_event_requires_a_business_date(self):
        with self.assertRaises(Failure):self.service.consume(event("training.scheduled",data={**self.p,"scheduledDate":None}))
        self.assertEqual({},self.db.quests)

    def test_metrics_does_not_issue_irreversible_day_penalties(self):
        self.p=payload(TODAY-timedelta(days=1));self.schedule();self.service.metrics(USER)
        self.assertEqual([],self.missed())

if __name__=="__main__":unittest.main()
