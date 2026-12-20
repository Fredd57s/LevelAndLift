import unittest
from dataclasses import replace
from datetime import date, datetime, timezone
from uuid import uuid4
from progress.core.analytics import AnalyticsQuery, AnalyticsService
from progress.core.model import Failure, Session, ZONE, instant
from tests.helpers import USER, session, payload

class AnalyticsTest(unittest.TestCase):
    def setUp(self):
        self.rows=[]
        self.service=AnalyticsService(lambda owner,start,end:[s for s in self.rows if s.user_id==owner],
                                     lambda:datetime(2027,2,15,20,tzinfo=timezone.utc))
    def read(self,start="2027-01-01",end="2027-01-31",**kwargs):
        return self.service.read(USER,AnalyticsQuery.parse(start,end,**kwargs))
    def add(self,day,**kwargs):
        s=session(date.fromisoformat(day),**kwargs);self.rows.append(s);return s
    def test_weight_volume_history_and_weekly_series_agree(self):
        self.add("2027-01-04",weight=10);self.add("2027-01-11",weight=20)
        result=self.read()
        self.assertEqual(900,result["summary"]["volumeKgReps"])
        self.assertEqual(20,result["summary"]["maxWeightKg"])
        self.assertEqual(900,sum(point["volumeKgReps"] or 0 for point in result["series"]))
        self.assertEqual(900,sum(item["value"] for item in result["history"]["items"]))
        self.assertTrue(result["series"][0]["partial"])
        self.assertIsNone(result["series"][0]["volumeKgReps"])
    def test_bodyweight_and_loaded_units_never_mix(self):
        self.add("2027-01-04",weight=0,reps=10);self.add("2027-01-11",weight=20,reps=5)
        result=self.read();self.assertEqual(30,result["summary"]["bodyweightRepetitions"])
        self.assertEqual(300,result["summary"]["volumeKgReps"])
        self.assertEqual({"VOLUME","REPETITIONS"},{item["metric"] for item in result["history"]["items"]})
    def test_empty_period_is_null_and_a_recorded_zero_remains_zero(self):
        empty=self.read();self.assertFalse(empty["hasRecords"]);self.assertIsNone(empty["summary"]["volumeKgReps"])
        self.add("2027-01-04",weight=20,reps=0)
        zero=self.read();self.assertTrue(zero["hasRecords"]);self.assertEqual(0,zero["summary"]["volumeKgReps"])
        self.assertEqual("NO_PREVIOUS_DATA",zero["comparison"]["changes"]["volumeKgReps"]["status"])
    def test_actual_completion_date_and_planned_compliance_are_independent(self):
        p=payload(date(2027,1,31),"COMPLETED",weight=10)
        p["completedAt"]="2027-02-01T05:00:00Z"
        self.rows.append(Session.parse(p,USER))
        january=self.read();february=self.read("2027-02-01","2027-02-10")
        self.assertFalse(january["hasRecords"]);self.assertEqual(1,january["summary"]["compliance"]["missedDays"])
        self.assertTrue(february["hasRecords"]);self.assertEqual(0,february["summary"]["compliance"]["plannedDays"])
    def test_midnight_timezone_boundary_is_inclusive(self):
        p=payload(date(2027,1,31),"COMPLETED");p["completedAt"]="2027-02-01T04:59:59Z"
        self.rows.append(Session.parse(p,USER));self.assertTrue(self.read()["hasRecords"])
        self.assertFalse(self.read("2027-02-01","2027-02-01")["hasRecords"])
    def test_neutral_days_and_incomplete_current_day_do_not_lower_rate(self):
        self.add("2027-02-14");self.add("2027-02-14",status="PENDING")
        self.add("2027-02-15",status="PENDING");self.add("2027-02-16",status="PENDING")
        self.add("2027-02-13",status="PAUSED");self.add("2027-02-12",status="CANCELLED")
        c=self.read("2027-02-01","2027-02-28")["summary"]["compliance"]
        self.assertEqual((1,0,1,2,2),(c["dueDays"],c["completedDays"],c["missedDays"],c["pendingDays"],c["neutralSessions"]))
        self.assertEqual(0,c["percentage"])
    def test_catalog_identity_survives_rename_and_legacy_names_are_separate(self):
        catalog=str(uuid4());other=str(uuid4())
        for day,name,id_ in (("2027-01-04","Press",catalog),("2027-01-11","Press banca",catalog),("2027-01-12","Press",other)):
            p=payload(date.fromisoformat(day),"COMPLETED",name=name);p["exercises"][0]["catalogId"]=id_;self.rows.append(Session.parse(p,USER))
        self.add("2027-01-13",name="Press")
        result=self.read(catalog_id=catalog);self.assertEqual(2,result["summary"]["recordCount"])
        self.assertEqual("press banca",next(e for e in result["exercises"] if e["catalogId"]==catalog)["name"])
        self.assertEqual(1,self.read(exercise=" PRESS ")["summary"]["recordCount"])
    def test_exercise_compliance_does_not_guess_unknown_plan_membership(self):
        self.add("2027-01-04",name="Press");self.add("2027-01-05",status="PENDING")
        c=self.read(exercise="press")["summary"]["compliance"]
        self.assertFalse(c["coverageComplete"]);self.assertIsNone(c["percentage"]);self.assertEqual(1,c["unclassifiedSessions"])
    def test_pagination_does_not_change_totals_or_chart(self):
        for day in ("2027-01-04","2027-01-11","2027-01-12"):self.add(day)
        page=self.read(limit=1,offset=1);full=self.read();self.assertEqual(1,len(page["history"]["items"]))
        self.assertEqual(3,page["history"]["total"]);self.assertEqual(full["summary"],page["summary"]);self.assertEqual(full["series"],page["series"])
    def test_comparison_has_no_infinite_percentage_for_zero_baseline(self):
        self.add("2026-12-15",weight=10,reps=0);self.add("2027-01-04",weight=10)
        change=self.read()["comparison"]["changes"]["volumeKgReps"]
        self.assertEqual("ZERO_BASELINE",change["status"]);self.assertIsNone(change["percentage"]);self.assertEqual(300,change["absolute"])
    def test_months_and_owner_scope(self):
        self.add("2027-01-04");self.add("2027-02-04")
        foreign=replace(self.rows[0],user_id=str(uuid4()));self.rows.append(foreign)
        result=self.read("2027-01-01","2027-02-15",group_by="month")
        self.assertEqual(2,len(result["series"]));self.assertEqual(2,result["summary"]["recordCount"])
        self.assertEqual("2027-02-28",result["series"][1]["periodEnd"])
    def test_range_selector_and_page_validation(self):
        for options in ({"start":"2027-02-01","end":"2027-01-01"},{"start":"2025-01-01","end":"2027-01-01"},
                        {"start":"2027-01-01","end":"2027-01-31","group_by":"day"},
                        {"start":"2027-01-01","end":"2027-01-31","exercise":""},
                        {"start":"2027-01-01","end":"2027-01-31","limit":0},
                        {"start":"2027-01-01","end":"2027-01-31","exercise":"press","catalog_id":str(uuid4())}):
            with self.assertRaises(Failure):AnalyticsQuery.parse(**options)

    def test_full_month_compares_calendar_months_with_different_lengths(self):
        self.add("2027-01-01");self.add("2027-01-31");self.add("2027-02-05")
        result=self.read("2027-02-01","2027-02-28",group_by="month")
        self.assertEqual("CALENDAR_PERIOD",result["comparison"]["mode"])
        self.assertEqual("2027-01-01",result["comparison"]["start"])
        self.assertEqual(2,result["comparison"]["summary"]["recordCount"])
    def test_wrong_owner_from_port_fails_closed(self):
        self.service.history=lambda *_:[replace(session(date(2027,1,4)),user_id=str(uuid4()))]
        with self.assertRaises(Failure):self.read()

    def test_exercise_target_is_required_even_when_partial_mission_closed_on_time(self):
        p=payload(date(2027,1,4),"COMPLETED",name="Press")
        p["completionRate"]=0.8
        p["exercises"][0]["sets"]=2
        p["exercises"] += [{"name":f"other{i}","sets":3,"reps":10,"weightKg":10,"targetSets":3} for i in range(4)]
        self.rows.append(Session.parse(p,USER))
        self.assertEqual(100,self.read()["summary"]["compliance"]["percentage"])
        selected=self.read(exercise="press")
        self.assertEqual(0,selected["summary"]["compliance"]["percentage"])
        self.assertEqual(400,selected["summary"]["volumeKgReps"])
