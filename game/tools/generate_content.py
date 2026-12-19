#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成《城市交流物语》v0.1 的数据文件（JSON）。
内容为原创/公版改写，按卡片模板 v2：每张打工卡 3 新句 + 3 回收句。
运行：python3 game/tools/generate_content.py
"""
import json, os, copy, random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data")
os.makedirs(DATA, exist_ok=True)


def dump(name, obj):
    with open(os.path.join(DATA, name), "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
    print("wrote", name, len(obj) if isinstance(obj, list) else "")


# ---------------------------------------------------------------- config
CONFIG = {
    "version": "0.3.0",
    "title": "这座城市的时薪",
    "title_en": "The Hourly Wage of This City",
    "subtitle": "城市交流物语",
    "subtitle_en": "City Talk Stories",
    "start_cash": 120,
    "start_energy": 100,
    "energy_cost_per_order": 22,
    "story_energy_cost": 4,
    "daily_skill_cap": 12,
    "beat_pay_divisor": 16.0,
    "rent_month1": 1500,
    "rent_month2": 1800,
    "share_addon": 500,
    "share_dividend_base": 1200,
    "proficiency_max": 100,
    "rent_buffer_mid_affinity": 30,
    "rent_buffer_high_affinity": 60,
    "proficiency_tiers": [
        {"min": 90, "coef": 1.40},
        {"min": 60, "coef": 1.25},
        {"min": 50, "coef": 1.15},
        {"min": 20, "coef": 1.05},
    ],
    "tier_thresholds": {"clear": 0.85, "basic": 0.60, "fuzzy": 0.40, "gate": 0.45},
    "tier_ratio": {"clear": 1.0, "basic": 0.75, "fuzzy": 0.5, "fail": 0.0},
    "tier_skill": {"clear": 3, "basic": 1, "fuzzy": 1, "fail": 0},
    "difficulties": {
        "choice": {
            "name": "只选选项", "name_en": "Choice Only", "mult": 0.6,
            "tag": "×0.6 · 不开口也能活，但时薪上限低",
            "desc": "从三个候选句里点一个。不给熟练度，不能获得熟练度加薪。",
            "desc_en": "Pick one of three sentences. No proficiency growth and no proficiency bonus.",
        },
        "read": {
            "name": "朗读预设句", "name_en": "Read Aloud", "mult": 1.0,
            "tag": "×1.0 · 主玩法",
            "desc": "看着英文句子，把你要说的话输入/念出来，按清晰度拿钱。",
            "desc_en": "Read the target sentence and type/speak it. Your clarity decides the pay.",
        },
        "memorize": {
            "name": "背诵", "name_en": "Memorize", "mult": 1.5,
            "tag": "×1.5 · 高能力上限",
            "desc": "只给中文提示，自己组织英文句子，回报最高。",
            "desc_en": "Only the Chinese prompt is shown. Produce the English yourself for 1.5× pay.",
        },
    },
    "periods": [
        {"id": 0, "name": "上午", "name_en": "Morning"},
        {"id": 1, "name": "下午", "name_en": "Afternoon"},
        {"id": 2, "name": "晚上", "name_en": "Evening"},
    ],
    "starting_affinity": {
        "lin": 10, "fang": 25, "zhou": 25, "wang": 5, "chen": 5,
        "alan": 0, "leo": 0, "xiaotang": 0, "liu": 0, "laozheng": 0,
        "xiaomei": 0, "qiangge": 0, "xiaoxu": 0, "laoma": 0,
        "xiaozhou": 0, "he": 0, "chenyi": 0,
    },
    "proficiency_start": 0,
    "wheel_radius_start": 2.0,
}

# ---------------------------------------------------------------- locations
LOCATIONS = [
    {"id": "home", "name": "出租屋", "name_en": "Rental Room", "district": "老城", "distance": 0, "kind": "home",
     "base_price": 0, "periods": [0, 1, 2], "accent": "#c88a5a",
     "desc": "周叔的楼，你的床位。看账单、休息、听邻居的脚步声。",
     "desc_en": "Mr. Zhou's building. Check the rent, rest, and listen to the neighbors."},
    {"id": "cafe", "name": "咖啡店", "name_en": "Cafe", "district": "老城", "distance": 0.5, "kind": "work",
     "base_price": 60, "periods": [0, 1], "accent": "#c98b5e",
     "desc": "方姐的店，林在这里带新人。早高峰永远缺一双手。",
     "desc_en": "Fang's cafe. Lin trains the new hires. The morning rush always needs hands."},
    {"id": "market", "name": "菜市场", "name_en": "Wet Market", "district": "老城", "distance": 1.5, "kind": "life",
     "base_price": 0, "periods": [0, 1], "accent": "#8fa36b",
     "desc": "收摊前的降价、鱼摊的水声、周叔挑菜的背影。",
     "desc_en": "Markdowns before closing, the fish stall, and Mr. Zhou picking vegetables."},
    {"id": "store", "name": "杂货商店", "name_en": "General Store", "district": "老城", "distance": 1.5, "kind": "shop",
     "base_price": 0, "periods": [0, 1, 2], "accent": "#c9a24a",
     "desc": "锅碗、工鞋、月卡和课程都在这条街上。每次采购要占掉一个时段。",
     "desc_en": "Pots, work shoes, transit passes and courses line this street. Every purchase costs one time slot."},
    {"id": "park", "name": "公园", "name_en": "Park", "district": "老城", "distance": 2, "kind": "story",
     "base_price": 0, "periods": [0, 1], "accent": "#6f9a78",
     "desc": "长椅、树影、周末的狗。城市在这里慢半拍。",
     "desc_en": "Benches, tree shade, weekend dogs. The city slows down here."},
    {"id": "community", "name": "社区中心", "name_en": "Community Center", "district": "老城", "distance": 2.5, "kind": "study",
     "base_price": 0, "periods": [0, 1], "accent": "#7d8fc4",
     "desc": "免费口语角、低价课程、贴在公告栏上的晚间班。",
     "desc_en": "A free speaking corner, cheap classes, and evening course notices on the board."},
    {"id": "convenience", "name": "便利店", "name_en": "Convenience Store", "district": "商业区", "distance": 3, "kind": "work",
     "base_price": 90, "periods": [0, 1, 2], "accent": "#e08b4f",
     "desc": "王姐的店。关东煮、夜班、永远响个不停的收银机。",
     "desc_en": "Wang's store. Oden, night shifts, and a cash register that never stops."},
    {"id": "restaurant", "name": "小餐馆", "name_en": "Small Restaurant", "district": "商业区", "distance": 4.5, "kind": "work",
     "base_price": 100, "periods": [0, 1, 2], "accent": "#c65f4a",
     "desc": "陈姨的午市和晚市。后厨很忙，盘子很烫。需要健康证。",
     "desc_en": "Aunt Chen's lunch and dinner rush. The kitchen is busy and the plates are hot. Health certificate required.",
     "requires_upgrade": "health_cert"},
    {"id": "bus_station", "name": "公交总站", "name_en": "Bus Terminal", "district": "商业区", "distance": 5, "kind": "transport",
     "base_price": 0, "periods": [0, 1, 2], "accent": "#8a8f9a",
     "desc": "老马的车、线路图、末班车。有人在这里来，也有人从这里走。",
     "desc_en": "Lao Ma's bus, route maps, the last bus. People arrive and leave here."},
    {"id": "library", "name": "图书馆", "name_en": "Library", "district": "学区", "distance": 6, "kind": "study",
     "base_price": 0, "periods": [0, 1], "accent": "#6b88b5",
     "desc": "小唐的真题、安静的自习室、可以续借的书。",
     "desc_en": "Xiaotang's test papers, quiet study rooms, and books you can renew."},
    {"id": "cinema", "name": "电影院", "name_en": "Cinema", "district": "商业区", "distance": 7, "kind": "life",
     "base_price": 0, "periods": [1, 2], "accent": "#7a5e98",
     "desc": "小周的检票口、散场后的人群、周末夜场。",
     "desc_en": "Xiaozhou's ticket gate, the crowd after the credits, weekend night shows."},
    {"id": "bar", "name": "酒吧", "name_en": "Bar", "district": "商业区", "distance": 8, "kind": "work",
     "base_price": 140, "periods": [2], "night_only": True, "accent": "#9c576f",
     "desc": "强哥的场子，Leo 调酒，阿岚唱歌。只有晚上开。",
     "desc_en": "Qiang's bar. Leo mixes drinks, Alan sings. Open only at night."},
    {"id": "hospital", "name": "医院", "name_en": "Hospital", "district": "医疗区", "distance": 12, "kind": "service",
     "base_price": 0, "periods": [0, 1], "accent": "#6f9fa6",
     "desc": "办健康证、体检、拿结果。何护士长在这里。",
     "desc_en": "Health certificates, checkups, test results. Head Nurse He works here."},
]

# ---------------------------------------------------------------- characters (17)
def sched(entries):
    return entries

CHARACTERS = [
    {"id": "lin", "name": "林", "name_en": "Lin", "role": "咖啡店同事", "role_en": "Cafe coworker", "age": 22,
     "color": "#d78a6a", "stance": "positive", "stake_depth": "深",
     "stance_reason": "你是她带的新人，她想在你身上看见自己没走错。",
     "demand": "要你一句“别走”。", "plan_b": "真的走，一个人去外地。",
     "unrelated_deadline": "3 月底前决定走不走。", "unchanging": "不同意“留下来就是因为怕输”。",
     "indep_goal": "攒钱离开这座城市，又怕走了没人记得她。",
     "low_aff": "客气，但不再主动搭话。", "quote": "算了，反正也涨不了几块钱。",
     "bio_zh": "小城市来的，大专毕业，来这座城市两年。句子短，遇到认真的话题就开玩笑岔开。",
     "bio_en": "From a small town, two years in the city. Short sentences; jokes her way out of serious talks.",
     "condition_note": "周末下午好感 ≥40 才会在公园出现。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "cafe", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "cafe", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "park", "condition": {"affinity": {"lin": 40}}},
     ]},
    {"id": "fang", "name": "方姐", "name_en": "Fang", "role": "咖啡店店长", "role_en": "Cafe manager", "age": 41,
     "color": "#b94b45", "stance": "positive", "stake_depth": "中",
     "stance_reason": "你干活靠谱，店里缺人。", "demand": "要你接排班与份额。",
     "plan_b": "招新人，或自己撑到退休。", "unrelated_deadline": "6 月咖啡师比赛报名。",
     "unchanging": "不同意“对人好就是吃亏”。", "indep_goal": "把开了九年的店继续撑下去。",
     "low_aff": "只派工单，不解释原因。", "quote": "客人骂你，你也要笑。这不是委屈，这是本事。",
     "bio_zh": "这家店开了九年，她是第二任店长。永远穿黑衬衫，袖子挽到肘。夸人是“还行”，骂人是“你脑子呢”。",
     "bio_en": "Nine years at the shop, second manager. Black shirt, rolled sleeves. Praise is 'not bad'; blame is loud.",
     "condition_note": "工作日下午好感 ≥30 才会在店里。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "cafe", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "cafe", "condition": {"affinity": {"fang": 30}}},
     ]},
    {"id": "zhou", "name": "周叔", "name_en": "Mr. Zhou", "role": "房东", "role_en": "Landlord", "age": 58,
     "color": "#a87a52", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你是租客，按时交钱就行。", "demand": "按时交租。",
     "plan_b": "换租客，这楼不缺人租。", "unrelated_deadline": "月底前修好三楼水管。",
     "unchanging": "不同意“年轻人不必吃苦”。", "indep_goal": "把楼里的事管好，等儿子一年回来一次。",
     "low_aff": "按合同办事，不赊账。", "quote": "押一付三，不讲价。橘子拿着，别客气。",
     "bio_zh": "退休工人，这栋楼是他年轻时厂里分的。三句不离天气和房租，心软的时候只说“这个月算了”。",
     "bio_en": "Retired factory worker who owns the building. Talks about weather and rent; softens by saying 'forget it this month'.",
     "condition_note": "好感决定欠租缓冲：<30 为 0 天，30–59 为 3 天，≥60 为 7 天。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "home", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "market", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "market", "condition": {}},
     ]},
    {"id": "alan", "name": "阿岚", "name_en": "Alan", "role": "酒吧主唱", "role_en": "Bar singer", "age": 26,
     "color": "#b06a9a", "stance": "neutral", "stake_depth": "中",
     "stance_reason": "你坐前排听完她唱，不玩手机。", "demand": "要你真听懂一首歌。",
     "plan_b": "继续唱别人的歌，教琴。", "unrelated_deadline": "年底前写完一首中文歌。",
     "unchanging": "不同意“唱英文就是装”。", "indep_goal": "写一首自己的中文歌，并敢唱出来。",
     "low_aff": "唱完就走，不接话。", "quote": "英文像一层壳，躲在里面唱，就不算我唱的。",
     "bio_zh": "本地人，白天在琴行教课，晚上在酒吧唱。爱用比喻，回答问题常常反问。",
     "bio_en": "Local singer and music teacher. Speaks in metaphors and answers questions with questions.",
     "condition_note": "周末下午好感 ≥30 才会在公园遛狗。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "bar", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "park", "condition": {"affinity": {"alan": 30}}},
     ]},
    {"id": "chen", "name": "陈先生", "name_en": "Mr. Chen", "role": "咖啡店常客", "role_en": "Cafe regular", "age": 47,
     "color": "#6f7d8c", "stance": "positive", "stake_depth": "深",
     "stance_reason": "你愿意读他的稿子。", "demand": "要一个读者。",
     "plan_b": "贴到网上，或者不写了。", "unrelated_deadline": "年底前投一次稿。",
     "unchanging": "不同意“写作要为读者改”。", "indep_goal": "写完那本没人看的小说，找到一个真读者。",
     "low_aff": "只点单，不聊稿子。", "quote": "你的句子没错，只是不像活人说的。",
     "bio_zh": "前出版社编辑，去年被裁。每天上午九点来，点一杯燕麦奶拿铁，坐靠窗位，写一本没人看的小说。",
     "bio_en": "Former editor, laid off last year. Oat milk latte at nine, window seat, writing a novel nobody reads.",
     "condition_note": "工作日下午好感 ≥20 才会在店里。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "cafe", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "cafe", "condition": {"affinity": {"chen": 20}}},
     ]},
    {"id": "wang", "name": "王姐", "name_en": "Wang", "role": "便利店店长", "role_en": "Store manager", "age": 38,
     "color": "#d08a4a", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你需要钱，她需要人。", "demand": "可靠顶班。",
     "plan_b": "找学生兼职，或自己熬。", "unrelated_deadline": "女儿下月补习费。",
     "unchanging": "不同意“女人不用那么拼”。", "indep_goal": "把店撑住，把女儿带大。",
     "low_aff": "只谈排班和工时。", "quote": "我不看你英语几级，我看你能站几个小时。",
     "bio_zh": "单亲妈妈，女儿上小学。白天管店，晚上盘货，常常连轴转。说话快，走路快，吃饭五分钟。",
     "bio_en": "Single mother, runs the store day and night. Fast talker, fast walker, five-minute meals.",
     "condition_note": "周末下午也在便利店。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "convenience", "condition": {}},
         {"day_type": "weekday", "period": 2, "location": "convenience", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "convenience", "condition": {}},
     ]},
    {"id": "xiaotang", "name": "小唐", "name_en": "Xiaotang", "role": "备考学生", "role_en": "Exam student", "age": 19,
     "color": "#77a6c9", "stance": "positive", "stake_depth": "浅",
     "stance_reason": "你陪她练过口语，不笑她。", "demand": "练伴。",
     "plan_b": "报班，或自己练。", "unrelated_deadline": "下月 12 号考试。",
     "unchanging": "不同意“考不过就完了”。", "indep_goal": "雅思过线，也想被人肯定一次。",
     "low_aff": "小声道歉，不敢打扰你。", "quote": "不好意思，这个位置有人吗？",
     "bio_zh": "大二，准备考雅思出国。说话时会不自觉地道歉，紧张时会重复你的问题。",
     "bio_en": "Sophomore preparing for IELTS. Apologizes constantly and repeats questions when nervous.",
     "condition_note": "周末下午在公园背单词。",
     "schedule": [
         {"day_type": "weekday", "period": 1, "location": "library", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "park", "condition": {}},
     ]},
    {"id": "leo", "name": "Leo", "name_en": "Leo", "role": "调酒师", "role_en": "Bartender", "age": 29,
     "color": "#d1784f", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你敢念错酒名。", "demand": "合伙人候选。",
     "plan_b": "自己盘店，或继续打工。", "unrelated_deadline": "隔壁铺子租约 3 个月后到期。",
     "unchanging": "不同意“移民就该安分”。", "indep_goal": "开一家自己的酒吧。",
     "low_aff": "调酒时话多，擦杯子时话少。", "quote": "念错没关系，敢念就行。",
     "bio_zh": "移民二代，父母开中餐馆。在酒吧调酒六年，中英混说，英文比中文顺。",
     "bio_en": "Second-generation immigrant, six years behind the bar. English comes easier than Chinese.",
     "condition_note": "周末晚上也在酒吧。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "bar", "condition": {}},
         {"day_type": "weekend", "period": 2, "location": "bar", "condition": {}},
     ]},
    {"id": "liu", "name": "刘婶", "name_en": "Aunt Liu", "role": "菜市场摊主", "role_en": "Market vendor", "age": 52,
     "color": "#8ca35e", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你常来买她的菜，不挑三拣四。", "demand": "照价付钱，别磨叽。",
     "plan_b": "卖给别的熟客。", "unrelated_deadline": "儿子下月交房租。",
     "unchanging": "不同意“小钱不算钱”。", "indep_goal": "把摊子守到儿子成家。",
     "low_aff": "只报价格，不搭话。", "quote": "小钱也是钱，日子就是这么一分一分过的。",
     "bio_zh": "只谈价、斤两，嘴上不饶人，秤却从来不缺。",
     "bio_en": "Talks prices and weights, sharp-tongued but never short on the scale.",
     "condition_note": "每天上午在菜市场。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "market", "condition": {}},
         {"day_type": "weekend", "period": 0, "location": "market", "condition": {}},
     ]},
    {"id": "laozheng", "name": "老郑", "name_en": "Old Zheng", "role": "酒吧常客", "role_en": "Bar regular", "age": 45,
     "color": "#7f6a75", "stance": "negative", "stake_depth": "浅",
     "stance_reason": "这位置是他唯一还占得住的东西。", "demand": "别碰他的座位和杯子。",
     "plan_b": "换一家酒吧继续坐。", "unrelated_deadline": "没人知道。",
     "unchanging": "不同意“新人该被照顾”。", "indep_goal": "守住吧台最左边那个座位。",
     "low_aff": "挑刺、阴阳怪气。", "quote": "我在这儿坐了六年，你算老几？",
     "bio_zh": "黑框眼镜，永远坐吧台最左边。他不是坏人，只是把“先来后到”看得比什么都重。",
     "bio_en": "Black-framed glasses, always the leftmost stool. Not evil, just obsessed with being here first.",
     "condition_note": "晚上在酒吧。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "bar", "condition": {}},
         {"day_type": "weekend", "period": 2, "location": "bar", "condition": {}},
     ]},
    {"id": "xiaomei", "name": "小梅", "name_en": "Xiaomei", "role": "隔壁租客", "role_en": "Neighbor", "age": 24,
     "color": "#bf8193", "stance": "negative", "stake_depth": "浅",
     "stance_reason": "你晚上的动静影响到她早班。", "demand": "晚上十点后安静。",
     "plan_b": "找房东投诉。", "unrelated_deadline": "明天早班。",
     "unchanging": "不同意“忍一忍就过去了”。", "indep_goal": "把早班和睡眠都保住。",
     "low_aff": "甩脸、敲门、投诉。", "quote": "你能不能小点声？我明天早班。",
     "bio_zh": "隔壁租客，早班，睡眠浅。说话不客气，但也不是无理取闹。",
     "bio_en": "Next-door neighbor with an early shift and light sleep. Blunt, not unreasonable.",
     "condition_note": "晚上在出租屋。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "home", "condition": {}},
         {"day_type": "weekend", "period": 2, "location": "home", "condition": {}},
     ]},
    {"id": "qiangge", "name": "强哥", "name_en": "Qiang", "role": "酒吧老板", "role_en": "Bar owner", "age": 50,
     "color": "#8f4e56", "stance": "negative", "stake_depth": "浅",
     "stance_reason": "他招你是因为便宜、能顶夜班。", "demand": "少说话，多干活，别惹常客。",
     "plan_b": "再招一个新人。", "unrelated_deadline": "上游酒水款月底到期。",
     "unchanging": "不同意“老板该给员工兜底”。", "indep_goal": "把酒吧流水撑住，把欠款还上。",
     "low_aff": "扣钱、加活、拖着不给。", "quote": "我招谁惹谁了？",
     "bio_zh": "说话像行规，算账像催债。他也被上游压着，所以只认得“顶得住”的人。",
     "bio_en": "Speaks in house rules and collects like a debt collector. Pressured from above, he only trusts people who hold up.",
     "condition_note": "工作日晚上在酒吧。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "bar", "condition": {}},
     ]},
    {"id": "xiaoxu", "name": "小徐", "name_en": "Xiao Xu", "role": "社区中心社工", "role_en": "Community worker", "age": 27,
     "color": "#7088bf", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你愿意来参加活动，她就把你当邻居。", "demand": "按时来、别怕开口。",
     "plan_b": "把口语角办给下一个人。", "unrelated_deadline": "月底活动材料要交。",
     "unchanging": "不同意“成年人学不会新语言”。", "indep_goal": "让社区中心晚上也亮着灯。",
     "low_aff": "公事公办，发一张课程表。", "quote": "说错了也没关系，这里没人收你的钱。",
     "bio_zh": "社区中心社工，负责口语角和晚间课程。说话温和，做事利落。",
     "bio_en": "Community worker running the speaking corner and evening classes. Gentle voice, efficient hands.",
     "condition_note": "工作日下午和周末下午在社区中心。",
     "schedule": [
         {"day_type": "weekday", "period": 1, "location": "community", "condition": {}},
         {"day_type": "weekend", "period": 1, "location": "community", "condition": {}},
     ]},
    {"id": "laoma", "name": "老马", "name_en": "Lao Ma", "role": "公交司机", "role_en": "Bus driver", "age": 54,
     "color": "#7f8a96", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你坐他的车，不催、不闹。", "demand": "上车投币，别拉家常耽误发车。",
     "plan_b": "照常开他的线路。", "unrelated_deadline": "月底车队安全考核。",
     "unchanging": "不同意“末班车可以早点走”。", "indep_goal": "把每一班车准点开到终点。",
     "low_aff": "只报站名，不多说一句。", "quote": "上车坐稳。这座城市晚上风大。",
     "bio_zh": "老司机，开了二十多年公交。话少，记得每一站的名字。",
     "bio_en": "Veteran bus driver, twenty-odd years on the road. Quiet, knows every stop by name.",
     "condition_note": "工作日白天在公交总站。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "bus_station", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "bus_station", "condition": {}},
     ]},
    {"id": "xiaozhou", "name": "小周", "name_en": "Xiao Zhou", "role": "电影院检票员", "role_en": "Usher", "age": 23,
     "color": "#9072ad", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你常来看电影，从不迟到。", "demand": "把票拿在手里，别挡后面的人。",
     "plan_b": "照常检票、散场、关灯。", "unrelated_deadline": "周末夜场排班。",
     "unchanging": "不同意“一个人看电影很奇怪”。", "indep_goal": "把每一场电影放完，把观众送走。",
     "low_aff": "只报影厅号。", "quote": "一个人看电影，也没什么不好。",
     "bio_zh": "电影院检票员，爱记住常客坐哪一排。",
     "bio_en": "Cinema usher who remembers which row the regulars prefer.",
     "condition_note": "晚上在电影院。",
     "schedule": [
         {"day_type": "weekday", "period": 2, "location": "cinema", "condition": {}},
         {"day_type": "weekend", "period": 2, "location": "cinema", "condition": {}},
     ]},
    {"id": "he", "name": "何护士长", "name_en": "Head Nurse He", "role": "医院护士长", "role_en": "Head nurse", "age": 45,
     "color": "#5e9a9f", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你按流程排队、按要求填表。", "demand": "说清楚哪里不舒服，按流程来。",
     "plan_b": "叫下一个号。", "unrelated_deadline": "周五前交体检报告。",
     "unchanging": "不同意“小毛病不用看”。", "indep_goal": "让每个来医院的人被认真对待。",
     "low_aff": "只讲流程和注意事项。", "quote": "休息不是偷懒，是工作的一部分。",
     "bio_zh": "护士长，说话简练，动作快，记得住每个复查病人的名字。",
     "bio_en": "Head nurse, brisk and precise, remembers every returning patient's name.",
     "condition_note": "工作日白天在医院。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "hospital", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "hospital", "condition": {}},
     ]},
    {"id": "chenyi", "name": "陈姨", "name_en": "Aunt Chen", "role": "小餐馆老板娘", "role_en": "Restaurant owner", "age": 49,
     "color": "#c96a55", "stance": "neutral", "stake_depth": "浅",
     "stance_reason": "你手脚利索，午市能顶住。", "demand": "别上错菜，别让客人等太久。",
     "plan_b": "再招一个熟手。", "unrelated_deadline": "周末菜市场进货。",
     "unchanging": "不同意“后厨忙就可以糊弄”。", "indep_goal": "把这家小餐馆的午市稳住。",
     "low_aff": "只报菜名、只催速度。", "quote": "菜可以慢一点，话不能少一句。",
     "bio_zh": "小餐馆老板娘，嗓门大，心不坏。忙起来连自己吃饭都忘。",
     "bio_en": "Restaurant owner with a loud voice and a decent heart. Forgets her own meals during the rush.",
     "condition_note": "工作日白天和周末上午在小餐馆。",
     "schedule": [
         {"day_type": "weekday", "period": 0, "location": "restaurant", "condition": {}},
         {"day_type": "weekday", "period": 1, "location": "restaurant", "condition": {}},
         {"day_type": "weekend", "period": 0, "location": "restaurant", "condition": {}},
     ]},
]

CUSTOM_SPEAKERS = {
    "customer": ("顾客", "Customer", "#b07a62"),
    "vendor": ("摊主", "Vendor", "#8fa36b"),
    "staff": ("站务员", "Station Staff", "#8a8f9a"),
    "librarian": ("图书管理员", "Librarian", "#6b88b5"),
    "narrator": ("旁白", "Narration", "#5b524a"),
    "nurse": ("护士", "Nurse", "#6f9fa6"),
    "mr_hale": ("Mr. Hale", "Mr. Hale", "#7d8fc4"),
    "rookie": ("新人", "Rookie", "#b07a62"),
}
CHAR_NAMES = {c["id"]: (c["name"], c["name_en"], c["color"]) for c in CHARACTERS}
for k, (zh, en, color) in CUSTOM_SPEAKERS.items():
    CHAR_NAMES[k] = (zh, en, color)
CHAR_NAMES["you"] = ("你", "You", "#c8553d")

# ---------------------------------------------------------------- upgrades (15)
UPGRADES = [
    {"id": "bus_card", "name": "公交月卡", "name_en": "Bus Pass", "category": "通勤", "category_en": "Transit",
     "state": "rent", "slot": "gear", "axis": "transit", "price": 30, "monthly_fee": 30,
     "icon": "巴", "color": "#7c9a86",
     "desc": "月卡覆盖 12km 内公交线路，不能接深夜的酒吧班。", "desc_en": "Covers bus routes within 12km; no late-night bar shifts.",
     "countable": "通勤半径 2→12km；但末班车后去不了酒吧", "countable_en": "Commute radius 2→12km; no bar after the last bus",
     "effects": {"radius_km": 12, "can_night": False}, "excludes": [],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "bike", "name": "二手自行车", "name_en": "Used Bicycle", "category": "通勤", "category_en": "Transit",
     "state": "buyout", "slot": "gear", "axis": "transit", "price": 180, "monthly_fee": 0,
     "icon": "车", "color": "#c98b5e",
     "desc": "买断。半径 5km，能骑去便利店和小餐馆，夜里也能骑。", "desc_en": "Permanent. 5km radius, reaches the store and restaurant, usable at night.",
     "countable": "通勤半径 2→5km；解锁便利店、小餐馆、公交总站", "countable_en": "Radius 2→5km; unlocks store, restaurant, bus terminal",
     "effects": {"radius_km": 5, "can_night": True}, "excludes": [],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "ebike", "name": "二手电单车", "name_en": "Used E-bike", "category": "通勤", "category_en": "Transit",
     "state": "buyout", "slot": "gear", "axis": "transit", "price": 1300, "monthly_fee": 80,
     "icon": "电", "color": "#b94b45",
     "desc": "买断，月养车费 ¥80。半径 8km，能接酒吧夜班；与地铁月卡互斥。", "desc_en": "Permanent, ¥80/month upkeep. 8km radius, night shifts; excludes subway pass.",
     "countable": "通勤半径 2→8km；解锁图书馆、电影院、酒吧夜班", "countable_en": "Radius 2→8km; unlocks library, cinema and bar night shifts",
     "effects": {"radius_km": 8, "can_night": True}, "excludes": ["subway_card"],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "subway_card", "name": "地铁月卡", "name_en": "Subway Pass", "category": "通勤", "category_en": "Transit",
     "state": "rent", "slot": "gear", "axis": "transit", "price": 120, "monthly_fee": 120,
     "icon": "铁", "color": "#5e7a9a",
     "desc": "月租。全城 25km 可达，包括医院和酒吧；与电单车互斥。", "desc_en": "Monthly. 25km citywide, includes hospital and bar; excludes e-bike.",
     "countable": "通勤半径 2→25km；解锁全部地点（含医院、酒吧）", "countable_en": "Radius 2→25km; unlocks every location incl. hospital and bar",
     "effects": {"radius_km": 25, "can_night": True}, "excludes": ["ebike"],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "shoes", "name": "防滑工鞋", "name_en": "Work Shoes", "category": "个人装备", "category_en": "Gear",
     "state": "buyout", "slot": "gear", "axis": "body", "price": 260, "monthly_fee": 0,
     "icon": "鞋", "color": "#9b7358",
     "desc": "买断。体力上限 +5，每单体力消耗 -15%。", "desc_en": "Permanent. Max energy +5, order energy cost -15%.",
     "countable": "体力上限 100→105；每单消耗 22→约 19", "countable_en": "Max energy 100→105; order cost 22→~19",
     "effects": {"energy_max_bonus": 5, "energy_cost_mult": 0.85}, "excludes": [],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "earphones", "name": "降噪耳机", "name_en": "Noise-Cancelling Earphones", "category": "个人装备", "category_en": "Gear",
     "state": "buyout", "slot": "gear", "axis": "focus", "price": 600, "monthly_fee": 0,
     "icon": "耳", "color": "#6f7d8c",
     "desc": "买断。流利度判定 +0.06，不降低标准；与词卡口袋本互斥。", "desc_en": "Permanent. Fluency +0.06 without lowering the standard; excludes word cards.",
     "countable": "流利度分 +0.06（机器噪声层）", "countable_en": "Fluency score +0.06 (machine-noise layer)",
     "effects": {"fluency_bonus": 0.06}, "excludes": ["flashcards"],
     "unlock": {"min_day": 3, "min_month": 1}},
    {"id": "flashcards", "name": "词卡口袋本", "name_en": "Pocket Word Cards", "category": "个人装备", "category_en": "Gear",
     "state": "consume", "slot": "gear", "axis": "focus", "price": 60, "monthly_fee": 0,
     "icon": "词", "color": "#d9a441",
     "desc": "一次性，本月底用完。每单免费重录次数 +1；与降噪耳机互斥。", "desc_en": "Consumable, expires at month end. +1 free retry per order; excludes earphones.",
     "countable": "每单免费重录 1→2 次", "countable_en": "Free retries per order 1→2",
     "effects": {"extra_free_retries": 1}, "excludes": ["earphones"],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "notepad", "name": "点单速记板", "name_en": "Order Notepad", "category": "个人装备", "category_en": "Gear",
     "state": "buyout", "slot": "gear", "axis": "tool", "price": 120, "monthly_fee": 0,
     "icon": "记", "color": "#b49b7b",
     "desc": "买断。自动跳过杂务拍，一单少做一个可数动作。", "desc_en": "Permanent. Auto-skips chore beats, one fewer action per order.",
     "countable": "每单自动跳过 1 个杂务拍", "countable_en": "Auto-skips 1 chore beat per order",
     "effects": {"skip_chores": True}, "excludes": [],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "review_desk", "name": "复盘台", "name_en": "Review Desk", "category": "个人装备", "category_en": "Gear",
     "state": "buyout", "slot": "gear", "axis": "tool", "price": 350, "monthly_fee": 0,
     "icon": "复", "color": "#7f8a96",
     "desc": "买断。熟练度获取 ×1.2（仍受每日 12 点上限约束）。", "desc_en": "Permanent. Proficiency gain ×1.2 (still capped at 12/day).",
     "countable": "清晰档熟练度 +3→约 +4", "countable_en": "Clear-grade proficiency +3→~4",
     "effects": {"skill_gain_mult": 1.2}, "excludes": [],
     "unlock": {"min_day": 3, "min_month": 1}},
    {"id": "health_cert", "name": "健康证", "name_en": "Health Certificate", "category": "资质证件", "category_en": "Credential",
     "state": "buyout", "slot": "identity", "axis": "", "price": 110, "monthly_fee": 0,
     "icon": "健", "color": "#6f9fa6",
     "desc": "买断。解锁小餐馆；餐饮类（咖啡店/小餐馆/酒吧）单拍基础价 +10%。也可在医院体检剧情中获得。", "desc_en": "Permanent. Unlocks restaurant; food venues +10% base pay. Also obtainable at hospital.",
     "countable": "解锁小餐馆；餐饮单拍基础价 +10%", "countable_en": "Unlocks restaurant; food venue base pay +10%",
     "effects": {"base_price_mult": {"cafe": 1.10, "restaurant": 1.10, "bar": 1.10}, "unlock_venues": ["restaurant"]},
     "excludes": [],
     "unlock": {"min_day": 1, "min_month": 1}},
    {"id": "barista_cert", "name": "咖啡师证", "name_en": "Barista Certificate", "category": "资质证件", "category_en": "Credential",
     "state": "buyout", "slot": "identity", "axis": "", "price": 600, "monthly_fee": 0,
     "icon": "咖", "color": "#c98b5e",
     "desc": "买断。咖啡店单拍基础价 +25%；需要咖啡店熟练度 ≥30、第 10 天起。", "desc_en": "Permanent. Cafe base pay +25%; requires cafe proficiency ≥30 and day 10+.",
     "countable": "咖啡店单拍基础价 +25%", "countable_en": "Cafe base pay +25%",
     "effects": {"base_price_mult": {"cafe": 1.25}}, "excludes": [],
     "unlock": {"min_day": 10, "min_month": 1, "skill": {"cafe": 30}}},
    {"id": "multi_store", "name": "多店兼职合同", "name_en": "Multi-Store Contract", "category": "资质证件", "category_en": "Credential",
     "state": "buyout", "slot": "identity", "axis": "", "price": 150, "monthly_fee": 0,
     "icon": "兼", "color": "#8a8f9a",
     "desc": "买断。一天可在两家不同打工店打工（时段仍为 3 个）。", "desc_en": "Permanent. Work at up to two different venues per day (still 3 periods).",
     "countable": "同日打工店数 1→2 家", "countable_en": "Distinct work venues per day 1→2",
     "effects": {"extra_work_venues": 2}, "excludes": [],
     "unlock": {"min_day": 5, "min_month": 1}},
    {"id": "cafe_share", "name": "咖啡店份额 20%", "name_en": "20% Cafe Share", "category": "店铺份额", "category_en": "Ownership",
     "state": "buyout", "slot": "identity", "axis": "", "price": 800, "monthly_fee": 0,
     "icon": "股", "color": "#b94b45",
     "desc": "第 15 天起、方姐好感 ≥50 可谈。参与月度分红与亏损；第二个月需追加 ¥500 或退出。", "desc_en": "Day 15+, Fang affinity ≥50. Monthly profit/loss; month 2 requires ¥500 add-on or exit.",
     "countable": "取得咖啡店 20% 份额；月底参与分红", "countable_en": "Gain 20% cafe share; monthly dividend",
     "effects": {"share": True, "monthly_dividend": 0.2}, "excludes": [],
     "unlock": {"min_day": 15, "min_month": 1, "affinity": {"fang": 50}}},
    {"id": "pronunciation_course", "name": "发音课", "name_en": "Pronunciation Course", "category": "自我投资", "category_en": "Self-investment",
     "state": "consume", "slot": "none", "axis": "", "price": 200, "monthly_fee": 0,
     "icon": "音", "color": "#d9a441",
     "desc": "一次性。永久提升流利度分 +0.04。", "desc_en": "One-time. Permanent fluency bonus +0.04.",
     "countable": "流利度分永久 +0.04", "countable_en": "Permanent fluency +0.04",
     "effects": {"fluency_bonus": 0.04}, "excludes": [],
     "unlock": {"min_day": 2, "min_month": 1}},
    {"id": "intonation_course", "name": "语调课", "name_en": "Intonation Course", "category": "自我投资", "category_en": "Self-investment",
     "state": "consume", "slot": "none", "axis": "", "price": 400, "monthly_fee": 0,
     "icon": "调", "color": "#c8553d",
     "desc": "一次性。需先上过发音课；永久提升流利度分 +0.06。", "desc_en": "One-time. Requires Pronunciation Course; permanent fluency +0.06.",
     "countable": "流利度分永久 +0.06", "countable_en": "Permanent fluency +0.06",
     "effects": {"fluency_bonus": 0.06}, "excludes": [],
     "unlock": {"min_day": 5, "min_month": 1, "requires_consumed": ["pronunciation_course"]}},
]

# ---------------------------------------------------------------- endings (20)
ENDINGS = [
    {"id": "bankrupt", "priority": 60, "title": "这个月没撑过去", "title_en": "The Month Didn't Hold",
     "lines": ["房租逾期，缓冲天数也用完了。", "房东收回了钥匙，你把行李装进两个袋子。", "你站在楼下，听见楼上的灯一盏盏熄灭。"],
     "quote": "熟练度还在。下一局，接着练。", "month": "any",
     "condition": {}},
    {"id": "second_branch", "priority": 58, "title": "你多了一家店", "title_en": "One More Store",
     "lines": ["第二个月，你成了便利店和咖啡店之间跑得最熟的人。", "多店合同被你用成了两条收入线，王姐开始让你带新人。", "你不再只算时薪，也开始算下个月的班表。"],
     "quote": "城市没变，只是你多了一扇能推开的门。", "month": "month2",
     "condition": {"month_min": 2, "owned_any": ["multi_store"], "min_skill": {"convenience": 30}}},
    {"id": "second_mentor", "priority": 57, "title": "你开始带人", "title_en": "You Start Training Others",
     "lines": ["第二个月，强哥把一个新人塞到你手里。", "你教他先擦杯子，再记酒名，最后才学怎么跟客人说话。", "新人问你怕不怕被超过，你说先把今晚过去。"],
     "quote": "你终于成了别人嘴里那个“带我的师傅”。", "month": "month2",
     "condition": {"month_min": 2, "min_skill": {"bar": 40}}},
    {"id": "second_share_kept", "priority": 56, "title": "第二个月也撑住了", "title_en": "Held Through Month Two",
     "lines": ["你把五百块追加款放在桌上，方姐数了两遍。", "这个月账上没剩多少，但店还开着，排班表上还有你的名字。", "方姐说：下个月再一起看账。"],
     "quote": "份额不是股份，是一张继续坐下来的椅子。", "month": "month2",
     "condition": {"month_min": 2, "flags_all": ["share_extra_paid"]}},
    {"id": "second_share_exited", "priority": 55, "title": "你退了份额", "title_en": "You Sold Your Share",
     "lines": ["你没有补那五百块。", "方姐把账本合上，说：“那就按说好的来。”", "你走出店门，第一次觉得这条街和自己没那么有关系了。"],
     "quote": "退出不是失败，是承认自己现在只能顾一头。", "month": "month2",
     "condition": {"month_min": 2, "flags_all": ["share_exited"]}},
    {"id": "second_small_room", "priority": 54, "title": "搬到了没窗的房间", "title_en": "A Room Without a Window",
     "lines": ["第二个月交完房租，你只剩不到一百五十块。", "你退掉了有窗的那间，搬到走廊尽头，白天也要开灯。", "墙很薄，但至少钥匙还在自己手里。"],
     "quote": "没窗的房间也能睡。明天还要上班。", "month": "month2",
     "condition": {"month_min": 2, "max_cash": 149}},
    {"id": "second_ordinary", "priority": 53, "title": "第二个月普通地过完", "title_en": "An Ordinary Second Month",
     "lines": ["第二个月也这样过完了。", "你交上了房租，认识了几个人的名字，学会了几句更顺口的话。", "城市没有记住你，但也没有把你赶走。"],
     "quote": "普通地过完，也是一种撑住。", "month": "month2",
     "condition": {"month_min": 2}},
    {"id": "combo_lin_leo", "priority": 45, "title": "你们两个人都在", "title_en": "Both of You Stayed",
     "lines": ["咖啡店和酒吧在同一条街，你两头跑。", "林留下了，Leo 的铺子也开起来了。", "你两头都欠着人情，两头都不好意思迟到。"],
     "quote": "这条街不大，刚好装下两个没走的人。", "month": "month1",
     "condition": {"flags_all": ["lin_stayed", "leo_shop"]}},
    {"id": "combo_alan_fang", "priority": 44, "title": "歌和账", "title_en": "Songs and Ledgers",
     "lines": ["一个在台上唱自己的歌，一个在柜台后算这个月的账。", "阿岚唱了中文，方姐把店撑到了月底。", "你在中间，替两个人递过话筒，也递过计算器。"],
     "quote": "有人负责唱，有人负责让灯继续亮着。", "month": "month1",
     "condition": {"flags_all": ["alan_sang"], "owned_any": ["cafe_share"]}},
    {"id": "combo_lin_alan", "priority": 43, "title": "留下来的人", "title_en": "Those Who Stayed",
     "lines": ["林没有上车，阿岚唱了一首自己的歌。", "两个人都不是因为你才留下。", "你只是刚好在场，刚好听见，刚好没有走。"],
     "quote": "留下来的人，有时候只需要一个在场的证人。", "month": "month1",
     "condition": {"flags_all": ["lin_stayed", "alan_sang"]}},
    {"id": "combo_qiang_leo", "priority": 42, "title": "两个人一起走", "title_en": "Two Left Together",
     "lines": ["你和 Leo 都离开了酒吧。", "强哥后来招了三个新人，没有一个干满一个月。", "你偶尔路过那条街，还能听见台上的歌。"],
     "quote": "走的人不欠解释，留下的人继续招人。", "month": "month1",
     "condition": {"flags_all": ["qiang_left", "leo_shop"]}},
    {"id": "combo_fang_qiang", "priority": 41, "title": "两个老板", "title_en": "Two Bosses",
     "lines": ["你在咖啡店占了份，在酒吧替强哥稳过场。", "方姐说你算半个自己人，强哥说你还算能用。", "两种“自己人”，你都没完全当上。"],
     "quote": "老板的“自己人”，从来不是白叫的。", "month": "month1",
     "condition": {"flags_all": ["qiang_saved"], "owned_any": ["cafe_share"]}},
    {"id": "three_lines", "priority": 40, "title": "你哪条线都没放下", "title_en": "All Lines Held",
     "lines": ["林、阿岚、Leo、方姐、强哥——至少三条线在你手里还连着。", "下个月会很忙，人情会互相撞车。", "但你暂时哪一个都不想放。"],
     "quote": "哪条线都没放下，也是一种选择。", "month": "month1",
     "condition": {"min_line_flags": 3, "line_flags": ["lin_stayed", "alan_sang", "leo_shop", "share_owned", "qiang_saved"]}},
    {"id": "lin_stayed", "priority": 30, "title": "她留下了", "title_en": "She Stayed",
     "lines": ["林把去外地的车票退了。", "她没有说是因为你，只说这座城市的公园还没逛完。", "第二天早班，她照常把杯子摆得很整齐。"],
     "quote": "她不是不想走，她只是想有人留她。", "month": "month1",
     "condition": {"flags_all": ["lin_stayed"]}},
    {"id": "lin_left", "priority": 29, "title": "她走了", "title_en": "She Left",
     "lines": ["林上了周日的车。", "她发来一条消息：窗外的城市像被谁按了静音。", "咖啡店早班少了一个人，方姐把排班表改了又改。"],
     "quote": "她不是想离开这座城市，她是想有人记得她在这儿待过。", "month": "month1",
     "condition": {"flags_all": ["lin_left"]}},
    {"id": "alan_sang", "priority": 25, "title": "她唱了中文", "title_en": "She Sang in Chinese",
     "lines": ["阿岚在酒吧唱了那首写了三年的中文歌。", "台下有人放下手机，强哥在吧台后没有催下一瓶酒。", "唱完她只说了一句：今天不算别人的歌。"],
     "quote": "她唱英文不是崇洋，是躲。现在她不躲了。", "month": "month1",
     "condition": {"flags_all": ["alan_sang"]}},
    {"id": "leo_shop", "priority": 20, "title": "店开了", "title_en": "The Shop Opened",
     "lines": ["Leo 盘下了隔壁铺子，招牌还没想好。", "第一晚只来了四桌客人，其中两桌是你带来的。", "他擦着杯子说：这杯还是没名字，但店先有了。"],
     "quote": "他调的酒都有名字，只有给自己的那杯没有。", "month": "month1",
     "condition": {"flags_all": ["leo_shop"]}},
    {"id": "share_kept", "priority": 15, "title": "份额还在", "title_en": "The Share Holds",
     "lines": ["月底算账，咖啡店没赚多少，但也没亏。", "方姐把二十 percent 的分红推到你面前：拿着，下个月还要一起扛。", "你第一次在一张纸上看见自己的名字和这家店写在一起。"],
     "quote": "这店她一个人撑了九年，现在她想试试两个人撑。", "month": "month1",
     "condition": {"flags_all": ["share_owned"]}},
    {"id": "player_left", "priority": 10, "title": "你走了", "title_en": "You Left",
     "lines": ["你上了那班车，没有告诉太多人。", "窗外的高架、菜市场、酒吧招牌一格一格退后。", "手机里还有几条没回的消息，其中一条问：明天早班你还来吗？"],
     "quote": "你也可以走。只是走了以后，这座城市仍然在亮。", "month": "month1",
     "condition": {"flags_all": ["player_left"]}},
    {"id": "ordinary", "priority": 0, "title": "普通的一个月", "title_en": "An Ordinary Month",
     "lines": ["三十天过完了，房租交上了。", "你没有留下谁，也没有被谁留下；学会了几句更顺口的话。", "下个月的排班表还没贴出来，但天已经亮了。"],
     "quote": "不是每个月都要发生大事。活着，交上房租，也算。", "month": "month1",
     "condition": {}},
]

# ---------------------------------------------------------------- phrase pools (语池)
# (id, en, zh, cue_en, cue_zh, cue_speaker)
POOLS = {
    "cafe": [
        ("c01", "Good morning, what can I get for you?", "早上好，您想喝点什么？", "Hi, I'd like to order something.", "你好，我想点些东西。", "customer"),
        ("c02", "Would you like that with oat milk?", "要加燕麦奶吗？", "Can I have a latte?", "可以给我一杯拿铁吗？", "customer"),
        ("c03", "Your total is six dollars and fifty cents.", "一共六块五。", "How much is it?", "多少钱？", "customer"),
        ("c04", "Sorry, the milk is running low today.", "抱歉，今天牛奶不多了。", "Could I get a large milk coffee?", "我可以来杯大杯奶咖吗？", "customer"),
        ("c05", "I'm sorry for the delay, we are busy.", "抱歉让您久等，我们有点忙。", "My order is taking a long time.", "我的单怎么这么久？", "customer"),
        ("c06", "Please take a seat and I'll bring it over.", "请先坐，我给您端过去。", "Should I wait here?", "我在这儿等吗？", "customer"),
        ("c07", "Would you like it hot or iced?", "您要热的还是冰的？", "I'd like a black coffee.", "我要一杯黑咖啡。", "customer"),
        ("c08", "Can I get a name for the order?", "请问订单写什么名字？", "One cappuccino, please.", "一杯卡布奇诺。", "customer"),
        ("c09", "The machine is broken this morning.", "今天早上机器坏了。", "Why is nobody making coffee?", "怎么没人做咖啡？", "customer"),
        ("c10", "I'll make that again for you right away.", "我马上给您重做。", "This latte tastes wrong.", "这杯拿铁味道不对。", "customer"),
        ("c11", "Here is your latte, enjoy!", "您的拿铁好了，请慢用。", "Is my latte ready?", "我的拿铁好了吗？", "customer"),
        ("c12", "The muffin is fresh out of the oven.", "松饼刚出炉。", "Do you have anything to eat?", "有什么吃的吗？", "customer"),
        ("c13", "We have a new seasonal drink today.", "我们今天有新款季节饮品。", "What do you recommend?", "有什么推荐？", "customer"),
        ("c14", "Would you like a receipt with that?", "需要小票吗？", "Here is my card.", "这是我的卡。", "customer"),
        ("c15", "Sorry, we're out of that today.", "抱歉，今天那个卖完了。", "One chocolate cake, please.", "来一块巧克力蛋糕。", "customer"),
        ("c16", "It will be ready in about five minutes.", "大概五分钟就好。", "How long will it take?", "要多久？", "customer"),
        ("c17", "Thanks for waiting, here you go.", "谢谢等待，给您。", "Is the order ready yet?", "好了吗？", "customer"),
        ("c18", "Have a nice day, see you tomorrow!", "祝您一天顺利，明天见！", "Thanks, bye.", "谢谢，再见。", "customer"),
        ("c19", "Let me check the back for you.", "我去后面帮您看看。", "Do you have any more cups?", "还有杯子吗？", "customer"),
        ("c20", "That will be twelve dollars in total.", "总共十二块。", "How much for two coffees?", "两杯咖啡多少钱？", "customer"),
    ],
    "convenience": [
        ("n01", "Welcome in! How can I help you today?", "欢迎光临！需要点什么？", "Hello?", "你好？", "customer"),
        ("n02", "Do you need a bag for that?", "需要袋子吗？", "I'll take these two bottles.", "我要这两瓶。", "customer"),
        ("n03", "That comes to twelve dollars and thirty cents.", "一共十二块三。", "How much is all this?", "这些一共多少钱？", "customer"),
        ("n04", "Here is your change, have a good night.", "找您的零钱，晚安。", "Here's twenty dollars.", "给您二十块。", "customer"),
        ("n05", "The hot food is fresh right now.", "热食刚做好。", "Is the oden still warm?", "关东煮还热吗？", "customer"),
        ("n06", "We're out of that flavor tonight.", "今晚那个口味卖完了。", "One spicy noodle cup, please.", "来一桶辣面。", "customer"),
        ("n07", "Do you have a membership card?", "您有会员卡吗？", "I'd like to buy these.", "我想买这些。", "customer"),
        ("n08", "Would you like me to heat it up?", "需要我帮您加热吗？", "Can I eat this now?", "这个现在能吃吗？", "customer"),
        ("n09", "Sorry, the card reader is not working.", "抱歉，刷卡机坏了。", "I'll pay by card.", "我刷卡。", "customer"),
        ("n10", "Could you show me your ID, please?", "请出示一下证件好吗？", "One beer, please.", "来一罐啤酒。", "customer"),
        ("n11", "The night shift starts at ten.", "夜班十点开始。", "What time does the night shift start?", "夜班几点开始？", "customer"),
        ("n12", "I can check the back room for you.", "我去仓库帮您看看。", "Do you have more toilet paper?", "还有卫生纸吗？", "customer"),
        ("n13", "Please put the basket over there.", "请把篮子放那边。", "Where should I put this basket?", "篮子放哪儿？", "customer"),
        ("n14", "We close in ten minutes.", "我们十分钟后关门。", "Can I still buy something?", "还能买东西吗？", "customer"),
        ("n15", "Would you like a receipt?", "需要小票吗？", "I'm done.", "我好了。", "customer"),
        ("n16", "The noodles are in aisle three.", "面条在三号货架。", "Where can I find instant noodles?", "泡面在哪儿？", "customer"),
        ("n17", "I'm sorry, we only take cash today.", "抱歉，今天只收现金。", "Can I pay with my phone?", "我可以用手机付吗？", "customer"),
        ("n18", "Thanks, come again soon.", "谢谢，欢迎再来。", "Okay, bye.", "好，再见。", "customer"),
        ("n19", "Let me scan that for you.", "我帮您扫一下。", "Here's the item.", "给，这个。", "customer"),
        ("n20", "Is there anything else you need?", "还需要别的吗？", "That's all for now.", "暂时就这些。", "customer"),
    ],
    "restaurant": [
        ("r01", "Welcome! How many people in your party?", "欢迎！请问几位？", "Hello, table for two.", "你好，两位。", "customer"),
        ("r02", "Are you ready to order?", "可以点菜了吗？", "We've been looking at the menu.", "我们看了一会儿菜单。", "customer"),
        ("r03", "Today's special is braised beef noodles.", "今天的特色是红烧牛肉面。", "What's good today?", "今天有什么好吃的？", "customer"),
        ("r04", "Would you like it spicy or mild?", "您要辣一点还是清淡一点？", "I'll have the beef noodles.", "我要牛肉面。", "customer"),
        ("r05", "Your food will be ready in ten minutes.", "您的菜十分钟就好。", "How long is the wait?", "要等多久？", "customer"),
        ("r06", "Sorry, that dish is sold out today.", "抱歉，今天那道菜卖完了。", "One mapo tofu, please.", "来一份麻婆豆腐。", "customer"),
        ("r07", "Can I get you something to drink?", "需要来点喝的吗？", "We're ready to order.", "我们可以点菜了。", "customer"),
        ("r08", "I'll bring the soup right away.", "汤马上给您端来。", "Where is our soup?", "我们的汤呢？", "customer"),
        ("r09", "Please be careful, the plate is hot.", "请小心，盘子很烫。", "Thanks for bringing the food.", "谢谢上菜。", "customer"),
        ("r10", "Would you like to pack the rest to go?", "剩下的需要打包吗？", "I can't finish this.", "我吃不完了。", "customer"),
        ("r11", "The kitchen is very busy right now.", "后厨现在很忙。", "Why is our food so late?", "我们的菜怎么这么慢？", "customer"),
        ("r12", "I'm sorry for the wait, here is your order.", "抱歉久等，您的菜来了。", "Finally! We were waiting.", "终于来了，我们等很久了。", "customer"),
        ("r13", "Would you like rice or noodles with that?", "配米饭还是面条？", "One chicken dish, please.", "来一份鸡肉。", "customer"),
        ("r14", "We close the kitchen at nine thirty.", "厨房九点半停止点单。", "Can we order one more dish?", "能再加一个菜吗？", "customer"),
        ("r15", "Let me refill your tea.", "我给您续点茶。", "My tea is empty.", "我的茶没了。", "customer"),
        ("r16", "That will be forty-eight dollars in total.", "一共四十八块。", "Check, please.", "买单。", "customer"),
        ("r17", "Please check if everything is all right.", "请看看合不合口味。", "Here is your food.", "您的菜来了。", "customer"),
        ("r18", "Sorry, I brought you the wrong dish.", "抱歉，上错菜了。", "I ordered fish, not chicken.", "我点的是鱼，不是鸡。", "customer"),
        ("r19", "Thank you for waiting so patiently.", "谢谢您耐心等待。", "We've been waiting a while.", "我们等了好一会儿了。", "customer"),
        ("r20", "Hope to see you again tomorrow.", "希望明天再见到您。", "Thanks, dinner was good.", "谢谢，晚饭很好吃。", "customer"),
    ],
    "bar": [
        ("b01", "Good evening, what can I get for you?", "晚上好，想喝点什么？", "Evening, I just got here.", "晚上好，我刚到。", "customer"),
        ("b02", "Would you like something sweet or strong?", "您想喝甜一点还是烈一点？", "I'm not sure what to drink.", "我还没想好喝什么。", "customer"),
        ("b03", "This one is on the house tonight.", "今晚这杯我请。", "How much is this drink?", "这杯多少钱？", "customer"),
        ("b04", "We have live music at nine.", "九点有现场演出。", "Is there anything happening tonight?", "今晚有什么节目吗？", "customer"),
        ("b05", "Would you like to close your tab now?", "现在结账吗？", "I think I'm done for the night.", "我今晚差不多了。", "customer"),
        ("b06", "The band is about to start.", "乐队马上开始。", "When does the music start?", "演出几点开始？", "customer"),
        ("b07", "Can I see your ID, please?", "请出示一下证件好吗？", "One whiskey, please.", "来一杯威士忌。", "customer"),
        ("b08", "Sorry, the ice machine is broken.", "抱歉，制冰机坏了。", "Could I get more ice?", "能多加点冰吗？", "customer"),
        ("b09", "I'll make you something off the menu.", "我给您调一杯菜单外的。", "Surprise me.", "给我个惊喜。", "customer"),
        ("b10", "Please keep the glass away from the stage.", "请把酒杯拿离舞台。", "Can I sit near the front?", "我能坐前排吗？", "customer"),
        ("b11", "Last call is at eleven thirty.", "十一点半最后点单。", "Can I order another round?", "能再来一轮吗？", "customer"),
        ("b12", "That will be eighteen dollars.", "一共十八块。", "How much do I owe?", "我该付多少？", "customer"),
        ("b13", "Do you want to start a tab?", "要开个账单吗？", "I'll have a few drinks tonight.", "我今晚要喝几杯。", "customer"),
        ("b14", "The singer will be back in five minutes.", "歌手五分钟后回来。", "Where did the singer go?", "歌手去哪儿了？", "customer"),
        ("b15", "I'm sorry, we don't have that wine.", "抱歉，我们没有那款酒。", "One bottle of red wine, please.", "来一瓶红酒。", "customer"),
        ("b16", "Take your time, no rush.", "不着急，慢慢看。", "I need a minute to choose.", "我需要一分钟选。", "customer"),
        ("b17", "Thank you for listening tonight.", "谢谢今晚来听歌。", "That was a beautiful song.", "那首歌真好听。", "customer"),
        ("b18", "Would you like a glass of water?", "要来杯水吗？", "This drink is strong.", "这杯酒很烈。", "customer"),
        ("b19", "We're closing in twenty minutes.", "我们二十分钟后打烊。", "Can we stay a little longer?", "我们能多待一会儿吗？", "customer"),
        ("b20", "See you next Friday night.", "下周五晚见。", "Good night, thanks.", "晚安，谢谢。", "customer"),
    ],
}

DISTRACTORS = {
    "home": [
        "The rent is due at the end of the month.",
        "I already paid the electricity bill.",
        "The water pipe is leaking again.",
        "Can I borrow a ladder from you?",
        "I'll be home before ten tonight.",
        "The room is small but quiet.",
    ],
    "market": [
        "These tomatoes look fresh today.",
        "How much is one kilo of potatoes?",
        "I'll take half a kilo, please.",
        "Do you have any change for ten dollars?",
        "The fish is cheaper in the afternoon.",
        "I'll cook noodles for dinner tonight.",
    ],
    "park": [
        "The weather is nice this afternoon.",
        "I like to walk here after work.",
        "The dog is running after a ball.",
        "There is a new bench near the lake.",
        "I'm learning English in my free time.",
        "Let's meet again next weekend.",
    ],
    "community": [
        "The class starts at seven in the evening.",
        "You can sign up at the front desk.",
        "We practice speaking for one hour.",
        "The teacher is very patient with beginners.",
        "Is this seat free for the workshop?",
        "I'll come to the speaking corner next week.",
    ],
    "bus_station": [
        "The next bus leaves in ten minutes.",
        "Please wait behind the yellow line.",
        "You need to transfer at the city center.",
        "The last bus is at eleven thirty.",
        "This bus stops near the hospital.",
        "Keep your ticket until you arrive.",
    ],
    "library": [
        "Please keep your voice down in the library.",
        "You can borrow up to five books at a time.",
        "The book you want is on the second floor.",
        "This table is for reading only.",
        "I need to return these books by Friday.",
        "The study room is open until nine.",
    ],
    "cinema": [
        "The movie starts at eight o'clock.",
        "Please turn off your phone during the film.",
        "Would you like popcorn or a drink?",
        "Show me your ticket at the door.",
        "The exit is on the left side.",
        "This film is based on a true story.",
    ],
    "hospital": [
        "Please fill out this form first.",
        "The doctor will see you in ten minutes.",
        "You need to come back for the test results.",
        "Take this medicine twice a day.",
        "The pharmacy is on the first floor.",
        "Please wait in the waiting room.",
    ],
}

def phrase_lookup(venue, pid):
    for p in POOLS[venue]:
        if p[0] == pid:
            return p
    raise KeyError(pid)

def speaker_info(sid):
    zh, en, color = CHAR_NAMES[sid]
    return {"speaker": sid, "speaker_name": zh, "speaker_name_en": en, "speaker_color": color}

# ---------------------------------------------------------------- card helpers
CARDS = []

def pick_wrongs(candidates, target, seed):
    cand = [c for c in candidates if c != target]
    out = []
    i = seed % len(cand)
    while len(out) < 2:
        c = cand[i % len(cand)]
        if c not in out:
            out.append(c)
        i += 1
        if i > len(cand) * 3:
            break
    return out

def make_beat(venue, target_en, target_zh, npc_en, npc_zh, speaker, is_new, seed, learning_id="", wrong_pool=None):
    pool = wrong_pool if wrong_pool else [p[1] for p in POOLS[venue]]
    wrongs = pick_wrongs(pool, target_en, seed)
    b = {
        "type": "say",
        "is_new": is_new,
        "learning_id": learning_id,
        "npc_en": npc_en, "npc_zh": npc_zh,
        "target_en": target_en, "target_zh": target_zh,
        "options": [target_en] + wrongs,
    }
    b.update(speaker_info(speaker))
    return b

def work_card(cid, venue, title, title_en, summary, summary_en, *, new_specs, pool_ids,
              priority=50, min_day=1, min_month=1, weekday="any", periods=None,
              requires_present=None, requires_flags=None, requires_affinity=None,
              requires_upgrade=None, repeatable=False, cooldown=0, tick="greeting",
              reward=None, choices=None, chore=None, seq=None):
    assert len(new_specs) == 3 and len(pool_ids) == 3
    beats = []
    if chore:
        cb = {"type": "chore", "chore": True, "npc_en": chore[1], "npc_zh": chore[0]}
        cb.update(speaker_info("narrator"))
        beats.append(cb)
    order = seq if seq else ["n0", "p0", "n1", "p1", "n2", "p2"]
    speakers = []
    new_texts = []
    recycle = []
    for i, pid in enumerate(pool_ids):
        p = phrase_lookup(venue, pid)
        recycle.append(p[1])
    for i, spec in enumerate(new_specs):
        new_texts.append(spec[3])
    for k, tok in enumerate(order):
        if tok.startswith("n"):
            idx = int(tok[1:])
            sp, npc_en, npc_zh, ten, tzh = new_specs[idx]
            b = make_beat(venue, ten, tzh, npc_en, npc_zh, sp, True, k * 5 + idx)
            b["learning_id"] = f"{cid}_new{idx+1}"
        else:
            idx = int(tok[1:])
            pid = pool_ids[idx]
            p = phrase_lookup(venue, pid)
            b = make_beat(venue, p[1], p[2], p[3], p[4], p[5], False, k * 5 + idx, learning_id=pid)
        beats.append(b)
        if b["speaker"] not in speakers:
            speakers.append(b["speaker"])
    rw = {"affinity": {}, "flags": [], "cash_bonus": 0, "energy": 0, "grants_upgrade": []}
    if reward:
        rw.update(reward)
    card = {
        "id": cid, "venue": venue, "title": title, "title_en": title_en,
        "kind": "work", "priority": priority, "repeatable": repeatable, "cooldown": cooldown,
        "min_day": min_day, "min_month": min_month, "weekday": weekday,
        "periods": periods if periods else [],
        "requires_present": requires_present or [],
        "requires_flags": requires_flags or [],
        "forbids_flags": [],
        "requires_affinity": requires_affinity or {},
        "requires_upgrade": requires_upgrade or [],
        "tick": tick, "characters": speakers,
        "summary": summary, "summary_en": summary_en,
        "learning": {"new": new_texts, "recycle": recycle},
        "reward": rw,
        "choices": [choices] if choices else [],
        "beats": beats,
    }
    CARDS.append(card)
    return card

def choice(prompt, prompt_en, options):
    return {"prompt": prompt, "prompt_en": prompt_en, "options": options}

def opt(text, text_en, flags=None, affinity=None, result=""):
    return {"text": text, "text_en": text_en, "flags": flags or [], "affinity": affinity or {}, "result": result}

# ---------------------------------------------------------------- 咖啡店 (8 cards)
work_card("cafe_m01", "cafe", "第一杯拿铁", "The First Latte",
    "入职第一天，林把你推到吧台前，方姐在远处看着。",
    "Your first shift. Lin pushes you to the counter while Fang watches from across the room.",
    new_specs=[
        ("lin", "You must be the new hire. The morning rush is about to start.", "你就是新来的吧。早高峰马上开始了。", "Good morning! I'm ready to learn.", "早上好！我准备好学了。"),
        ("fang", "Don't just stand there. Take the next order.", "别站着，接下一单。", "Would you like it hot or iced today?", "您今天要热的还是冰的？"),
        ("customer", "I'll take a latte to go, please.", "我要一杯拿铁带走。", "Here is your latte, please enjoy.", "您的拿铁好了，请慢用。"),
    ],
    pool_ids=["c01", "c03", "c18"], priority=100, min_day=1, min_month=1, periods=[0],
    requires_present=["lin", "fang"], tick="greeting",
    reward={"affinity": {"lin": 3, "fang": 3}, "flags": ["cafe_intro_done"]})

work_card("cafe_m02", "cafe", "燕麦奶常客", "The Oat Milk Regular",
    "陈先生每天九点来，只点燕麦奶拿铁。今天他多看了你一眼。",
    "Mr. Chen comes at nine for an oat milk latte. Today he looks at you a second longer.",
    new_specs=[
        ("chen", "I come here every morning. Same drink as always.", "我每天早上都来，老样子。", "We have oat milk, no extra charge.", "我们有燕麦奶，不加钱。"),
        ("chen", "Your latte is a little too sweet for me.", "你的拿铁对我来说有点太甜了。", "Would you like me to make it less sweet?", "需要我做得不那么甜吗？"),
        ("chen", "I'll sit by the window and write for a while.", "我坐窗边写一会儿。", "I'll bring it to your table.", "我给您端到桌上。"),
    ],
    pool_ids=["c01", "c11", "c14"], priority=90, min_day=2, min_month=1, periods=[0],
    requires_flags=["cafe_intro_done"], requires_present=["chen"], tick="boundary",
    reward={"affinity": {"chen": 6}, "flags": ["cafe_chen_oat"]})

work_card("cafe_m03", "cafe", "机器坏了", "The Machine Is Down",
    "浓缩咖啡机在排队最长的时候停了。方姐让你先稳住客人。",
    "The espresso machine dies at the worst moment. Fang tells you to hold the line.",
    new_specs=[
        ("lin", "The espresso machine just stopped again.", "浓缩咖啡机又停了。", "I'm sorry, the machine is not working.", "抱歉，机器现在不能用。"),
        ("fang", "We can't lose the customers in line.", "不能让排队的客人走掉。", "We can make you a cold brew instead.", "我们可以给您换成冷萃。"),
        ("customer", "I'm in a hurry. How long will it take?", "我赶时间，要等多久？", "I'll fix it as fast as I can.", "我会尽快修好。"),
    ],
    pool_ids=["c05", "c09", "c10"], priority=80, min_day=5, min_month=1, periods=[0],
    requires_flags=["cafe_intro_done"], requires_present=["fang", "lin"], tick="advocate",
    reward={"affinity": {"fang": 5, "lin": 2}, "flags": ["cafe_machine_broken"]})

work_card("cafe_m04", "cafe", "店长的排班", "The Manager's Rota",
    "机器修好后的第二天，方姐第一次问你周五晚上能不能留下。",
    "The day after the repair, Fang asks if you can stay on Friday night.",
    new_specs=[
        ("fang", "You handled the rush better than I expected.", "高峰期你处理得比我想的好。", "Thank you for trusting me with the shift.", "谢谢您放心把班交给我。"),
        ("fang", "I need someone reliable for Friday night.", "周五晚上我需要个靠谱的人。", "Could I have Friday evening off?", "周五晚上我可以请个假吗？"),
        ("lin", "She never says that to new people.", "她从来不对新人这么说。", "I can work the morning shift tomorrow.", "我明天可以上早班。"),
    ],
    pool_ids=["c13", "c16", "c19"], priority=70, min_day=8, min_month=1, periods=[1],
    requires_flags=["cafe_machine_broken"], requires_present=["fang", "lin"], tick="debt",
    reward={"affinity": {"fang": 7, "lin": 2}, "flags": ["cafe_shift_trust"]})

work_card("cafe_m05", "cafe", "陈先生的稿子", "Mr. Chen's Draft",
    "陈先生把一叠打印纸推到吧台上，纸角被反复摩挲得发毛。",
    "Mr. Chen slides a stack of pages across the counter, corners worn soft.",
    new_specs=[
        ("chen", "I finished a chapter. Nobody has read it.", "我写完了一章，还没人读过。", "I would like to read your story.", "我想读读你的故事。"),
        ("chen", "You don't have to be nice. Just tell me the truth.", "你不用客气，跟我说实话。", "I'll tell you what I really think.", "我会告诉你我的真实想法。"),
        ("chen", "Maybe I should stop writing after this.", "也许写完这次我就不写了。", "You don't have to stop if you still care about it.", "如果你还在意，就不一定要停。"),
    ],
    pool_ids=["c12", "c15", "c17"], priority=65, min_day=10, min_month=1, periods=[0, 1],
    requires_flags=["cafe_chen_oat"], requires_present=["chen"], requires_affinity={"chen": 10},
    tick="secret",
    reward={"affinity": {"chen": 8}, "flags": ["cafe_chen_draft"]})

work_card("cafe_m06", "cafe", "两个人撑店", "Two People, One Shop",
    "打烊后，方姐把账本推到你面前。她第一次用了“我们”。",
    "After closing, Fang pushes the ledger toward you. For the first time she says 'we'.",
    new_specs=[
        ("fang", "This shop has been mine for nine years. I'm tired.", "这家店我撑了九年，我累了。", "I can help you run the shop.", "我可以帮您一起把店撑起来。"),
        ("fang", "I don't know if the numbers still work.", "我不知道账还算不算得过来。", "Let's look at the numbers together.", "我们一起看看账吧。"),
        ("fang", "People leave this city all the time.", "这座城市里总有人离开。", "I'm not going anywhere this month.", "这个月我哪儿也不去。"),
    ],
    pool_ids=["c06", "c14", "c20"], priority=60, min_day=14, min_month=1, periods=[1],
    requires_flags=["cafe_shift_trust"], requires_present=["fang"], requires_affinity={"fang": 35},
    tick="initiate",
    reward={"affinity": {"fang": 10}, "flags": ["cafe_share_talk"]},
    choices=choice("方姐把账本推到你面前。", "Fang pushes the ledger toward you.", [
        opt("一起把店撑下去", "Let's keep the shop going together", ["share_interest"], {"fang": 2}, "方姐点点头，没再说什么。她把账本翻到了下一页。"),
        opt("先把这周排班排好", "Let's sort this week's rota first", [], {"fang": 1}, "她合上账本：“先干活。”"),
    ]))

work_card("cafe_m2_01", "cafe", "第二个月的账本", "The Second Month's Ledger",
    "第二个月，账本上多了一行“追加投入”。方姐在等你的答案。",
    "In month two, the ledger has a new line: additional investment. Fang is waiting.",
    new_specs=[
        ("fang", "The landlord wants the rent earlier this month.", "房东这个月要提前收租。", "We should check the numbers before we spend anything.", "花钱之前我们先看看账。"),
        ("fang", "The supplier raised his price again.", "供货商又涨价了。", "Can we change the menu to cut costs?", "我们能改菜单来省成本吗？"),
        ("fang", "If we make it through this month, we keep the shop.", "这个月撑过去，店就还在。", "I'll take the morning shift and help with the orders.", "我上早班，也帮忙订货。"),
    ],
    pool_ids=["c13", "c16", "c20"], priority=95, min_day=3, min_month=2, periods=[0, 1],
    requires_present=["fang"], tick="debt",
    reward={"affinity": {"fang": 4}, "flags": ["m2_cafe_ledger"]})

work_card("cafe_repeat", "cafe", "咖啡店日常", "Cafe Shift",
    "咖啡店的普通班次：擦柜台、点单、找零、送客。",
    "An ordinary shift at the cafe: wipe, take orders, make change, say goodbye.",
    new_specs=[
        ("customer", "Hi, can I get a latte to go?", "你好，一杯拿铁带走。", "Here is your latte, please enjoy.", "您的拿铁好了，请慢用。"),
        ("customer", "Could you clean this table?", "能擦一下这张桌子吗？", "I'll wipe the table right away.", "我马上把桌子擦干净。"),
        ("customer", "I'd like something cold today.", "今天我想喝点冰的。", "Would you like it hot or iced?", "您要热的还是冰的？"),
    ],
    pool_ids=["c03", "c14", "c18"], priority=10, min_day=1, min_month=1, periods=[0, 1],
    repeatable=True, cooldown=0, tick="greeting",
    chore=("擦一遍柜台，把杯子摆整齐。", "Wipe the counter and line up the cups."))

# ---------------------------------------------------------------- 便利店 (6 cards)
work_card("conv_m01", "convenience", "夜班面试", "Night Shift Interview",
    "王姐把排班表拍在收银台上，问你站不站得住。",
    "Wang slaps the rota on the counter and asks if you can stand the hours.",
    new_specs=[
        ("wang", "I need someone for the night shift. Can you stand for hours?", "夜班缺人，你能站几个小时吗？", "I can work the night shift.", "我可以上夜班。"),
        ("wang", "It gets busy around midnight.", "半夜那会儿特别忙。", "I'm good at staying calm when it's busy.", "忙的时候我能保持冷静。"),
        ("wang", "Don't be late on your first day.", "第一天别迟到。", "When can I start?", "我什么时候能开始？"),
    ],
    pool_ids=["n01", "n03", "n18"], priority=100, min_day=2, min_month=1, periods=[2],
    requires_present=["wang"], tick="greeting",
    reward={"affinity": {"wang": 5}, "flags": ["conv_hired"]})

work_card("conv_m02", "convenience", "关东煮的夜晚", "Oden Night",
    "深夜的关东煮冒着热气，一个刚下班的客人站在柜台前不肯走。",
    "Oden steams at midnight. A customer just off work lingers at the counter.",
    new_specs=[
        ("customer", "Is the oden still hot?", "关东煮还热吗？", "The hot food is fresh right now.", "热食刚做好，正热着。"),
        ("customer", "Can I get more soup?", "能多加点汤吗？", "Would you like me to add more soup?", "要我给您加点汤吗？"),
        ("wang", "Careful, the cup is burning hot.", "小心，杯子很烫。", "Please be careful, the cup is very hot.", "请小心，杯子很烫。"),
    ],
    pool_ids=["n02", "n05", "n08"], priority=85, min_day=4, min_month=1, periods=[2],
    requires_flags=["conv_hired"], requires_present=["wang"], tick="boundary",
    reward={"affinity": {"wang": 4}, "flags": ["conv_night_snack"]})

work_card("conv_m03", "convenience", "刷不了卡", "The Card Reader Is Down",
    "刷卡机在最后一单的时候黑了屏。后面还排着三个人。",
    "The card reader dies on the last customer. Three more are waiting.",
    new_specs=[
        ("customer", "I'll pay by card.", "我刷卡。", "I'm sorry, the card reader is down.", "抱歉，刷卡机坏了。"),
        ("customer", "I don't have any cash on me.", "我身上没现金。", "I'll call my manager to help us.", "我叫店长来帮我们。"),
        ("customer", "Can I come back tomorrow to pay?", "我明天回来付可以吗？", "That's fine, I can hold it for you.", "可以，我帮您留着。"),
    ],
    pool_ids=["n04", "n12", "n17"], priority=80, min_day=7, min_month=1, periods=[2],
    requires_flags=["conv_hired"], requires_present=["wang"], tick="debt",
    reward={"affinity": {"wang": 5}, "flags": ["conv_reader_broken"]})

work_card("conv_m04", "convenience", "代班家长会", "Covering the Parent Meeting",
    "王姐的女儿明天下午开家长会，她第一次开口问你能不能代班。",
    "Wang's daughter has a parent meeting tomorrow. For the first time she asks you to cover.",
    new_specs=[
        ("wang", "My daughter's parent meeting is tomorrow afternoon.", "我闺女明天下午开家长会。", "You can count on me to cover the shift.", "您放心，我可以替班。"),
        ("wang", "I've never left this store to anyone.", "这店我还没交给过谁。", "I'll make sure the store stays open.", "我会保证店正常开着。"),
        ("wang", "Call me if anything goes wrong.", "有事就给我打电话。", "Go to the meeting, I'll handle things here.", "您去开会，这里交给我。"),
    ],
    pool_ids=["n11", "n13", "n20"], priority=70, min_day=11, min_month=1, periods=[2],
    requires_flags=["conv_reader_broken"], requires_present=["wang"], requires_affinity={"wang": 15},
    tick="advocate",
    reward={"affinity": {"wang": 8}, "flags": ["wang_covered"], "cash_bonus": 20})

work_card("conv_m2_01", "convenience", "便利店分店", "The Second Store",
    "第二个月，王姐说附近要开一家分店，问你愿不愿意两头跑。",
    "In month two, Wang says a branch is opening nearby and asks if you can split your time.",
    new_specs=[
        ("wang", "They want a second store near the bus station.", "公交站旁边要开第二家店。", "If you need someone to run it, I can help.", "如果需要人管，我可以帮忙。"),
        ("wang", "It's more hours, but the pay is better.", "工时更多，钱也更多。", "I can handle the morning shift at both stores.", "两家店的早班我都能顶。"),
        ("wang", "Don't promise me if you can't keep up.", "顶不住就别答应我。", "I'll tell you honestly if it gets too much.", "如果太累，我会老实告诉您。"),
    ],
    pool_ids=["n03", "n12", "n20"], priority=95, min_day=4, min_month=2, periods=[0, 1, 2],
    requires_present=["wang"], tick="initiate",
    reward={"affinity": {"wang": 4}, "flags": ["m2_conv_branch"]})

work_card("conv_repeat", "convenience", "便利店早班", "Store Morning Shift",
    "便利店的普通早班：补货、扫码、找零、送客。",
    "An ordinary morning shift: stock, scan, make change, say goodbye.",
    new_specs=[
        ("customer", "One hot coffee and a steamed bun, please.", "一杯热咖啡和一个包子。", "Here is your hot coffee and bun.", "您的热咖啡和包子。"),
        ("customer", "I need breakfast before the bus.", "我赶公交前想买点早饭。", "The breakfast set is on the counter.", "早餐套餐在柜台上。"),
        ("customer", "Thanks for opening so early.", "谢谢你们这么早开门。", "Have a good morning!", "早上好，祝您今天顺利。"),
    ],
    pool_ids=["n01", "n03", "n20"], priority=10, min_day=1, min_month=1, periods=[0],
    repeatable=True, cooldown=0, tick="greeting",
    chore=("把货架上的饮料补齐，擦一遍收银台。", "Restock the drinks and wipe the counter."))

work_card("conv_repeat_noon", "convenience", "便利店下午班", "Store Afternoon Shift",
    "便利店的普通下午班：补货、扫码、找零、送客。",
    "An ordinary afternoon shift: stock, scan, make change, say goodbye.",
    new_specs=[
        ("customer", "It's so hot today. One cold drink, please.", "今天太热了，来瓶冷饮。", "Would you like it iced?", "要冰的吗？"),
        ("customer", "Where can I find the ice cream?", "冰淇淋在哪儿？", "The ice cream is in the freezer by the door.", "冰淇淋在门边的冰柜里。"),
        ("customer", "I need a snack for the kids after school.", "放学了，给孩子买点零食。", "The snacks are on aisle two.", "零食在二号货架。"),
    ],
    pool_ids=["n02", "n03", "n20"], priority=11, min_day=1, min_month=1, periods=[1],
    repeatable=True, cooldown=0, tick="greeting",
    chore=("把饮料柜补齐，擦一遍收银台。", "Restock the drink fridge and wipe the counter."))

work_card("conv_repeat_night", "convenience", "便利店夜班", "Store Night Shift",
    "便利店的普通夜班：补货、扫码、找零、送客。",
    "An ordinary night shift: stock, scan, make change, say goodnight.",
    new_specs=[
        ("customer", "I need something quick for dinner.", "我晚饭想随便买点。", "Welcome in! The sandwiches are fresh.", "欢迎光临！三明治是新鲜的。"),
        ("customer", "Where can I find instant noodles?", "泡面在哪儿？", "The noodles are in aisle three.", "面条在三号货架。"),
        ("customer", "Is it safe to walk home now?", "现在走回家安全吗？", "Have a safe walk home tonight.", "今晚回家路上小心。"),
    ],
    pool_ids=["n03", "n02", "n04"], priority=10, min_day=1, min_month=1, periods=[2],
    repeatable=True, cooldown=0, tick="greeting",
    chore=("把货架上的饮料补齐，擦一遍收银台。", "Restock the drinks and wipe the counter."))

# ---------------------------------------------------------------- 小餐馆 (5 cards)
work_card("rest_m01", "restaurant", "第一天的午市", "First Lunch Rush",
    "陈姨把你领进后厨，围裙还没系好，午市就开始了。",
    "Aunt Chen leads you into the kitchen. The lunch rush starts before your apron is tied.",
    new_specs=[
        ("chenyi", "New face! The lunch rush starts in ten minutes.", "新面孔！午市十分钟后开始。", "I'm ready to help. Where should I start?", "我准备好了，从哪儿开始？"),
        ("customer", "We're a group of four. Is there a table?", "我们四个人，有桌吗？", "Please follow me, I'll show you to your table.", "请跟我来，我带您入座。"),
        ("customer", "What's good today?", "今天有什么好吃的？", "Today's special is braised beef noodles.", "今天的特色是红烧牛肉面。"),
    ],
    pool_ids=["r02", "r04", "r09"], priority=100, min_day=3, min_month=1, periods=[0, 1],
    requires_upgrade=["health_cert"], requires_present=["chenyi"], tick="greeting",
    reward={"affinity": {"chenyi": 5}, "flags": ["rest_hired"]})

work_card("rest_m02", "restaurant", "上错菜", "The Wrong Dish",
    "你把鱼端到了点鸡的客人面前。陈姨在后厨门口看着你。",
    "You serve fish to the customer who ordered chicken. Aunt Chen watches from the kitchen door.",
    new_specs=[
        ("customer", "I ordered fish, not chicken.", "我点的是鱼，不是鸡。", "I'm so sorry, I brought the wrong dish.", "非常抱歉，我上错菜了。"),
        ("customer", "How long will the right one take?", "正确的菜要多久？", "I'll change it for you right away.", "我马上给您换。"),
        ("chenyi", "Fix it before the customer complains.", "趁客人投诉前处理好。", "Your correct order will be out in five minutes.", "您点的菜五分钟内上来。"),
    ],
    pool_ids=["r05", "r12", "r19"], priority=85, min_day=6, min_month=1, periods=[0, 1],
    requires_flags=["rest_hired"], requires_present=["chenyi"], tick="boundary",
    reward={"affinity": {"chenyi": 4}, "flags": ["rest_wrong_dish"]})

work_card("rest_m03", "restaurant", "后厨催单", "Chasing the Kitchen",
    "晚市压了十几张单，陈姨把点菜单塞到你手里。",
    "Dinner tickets are piling up. Aunt Chen shoves a stack into your hands.",
    new_specs=[
        ("chenyi", "The kitchen is buried tonight. Go check the orders.", "后厨今晚压单了，去催一下。", "The kitchen is very busy tonight.", "后厨今晚非常忙。"),
        ("customer", "We've been waiting for twenty minutes.", "我们等了二十分钟了。", "I'll check on your order right now.", "我马上去看看您的单。"),
        ("customer", "Can we at least get some tea?", "能先给我们上点茶吗？", "Please give us a few more minutes.", "请再给我们几分钟。"),
    ],
    pool_ids=["r05", "r08", "r15"], priority=75, min_day=9, min_month=1,
    requires_flags=["rest_wrong_dish"], requires_present=["chenyi"], tick="advocate",
    reward={"affinity": {"chenyi": 4}, "flags": ["rest_rush"]})

work_card("rest_m04", "restaurant", "打包与道别", "Pack It Up",
    "午市最后一位客人吃不完，招手叫你过去。陈姨在柜台后数钱。",
    "The last lunch customer can't finish and waves you over. Aunt Chen counts cash behind the counter.",
    new_specs=[
        ("customer", "I can't finish this. Can I take it home?", "我吃不完了，能带走吗？", "Would you like to take the rest home?", "剩下的需要打包带走吗？"),
        ("customer", "Thank you, the food was good.", "谢谢，菜很好吃。", "I'll pack it carefully for you.", "我给您仔细打包。"),
        ("chenyi", "You're getting faster. Don't let it go to your head.", "你手脚快了，别飘。", "Thank you for coming in today.", "谢谢您今天来。"),
    ],
    pool_ids=["r13", "r16", "r20"], priority=65, min_day=12, min_month=1, periods=[0, 1],
    requires_flags=["rest_rush"], requires_present=["chenyi"], tick="initiate",
    reward={"affinity": {"chenyi": 5}, "flags": ["rest_packed"]})

work_card("rest_repeat", "restaurant", "餐馆午市日常", "Restaurant Lunch Shift",
    "小餐馆的普通午市：领位、点菜、端菜、收盘子。",
    "An ordinary lunch shift: seat guests, take orders, serve, clear plates.",
    new_specs=[
        ("customer", "Could we sit by the window?", "我们能坐窗边吗？", "Please take a seat by the window.", "请坐窗边那张桌子。"),
        ("customer", "It's chilly in here.", "这里有点冷。", "I'll bring you some hot tea.", "我给您端点热茶来。"),
        ("customer", "We need a minute to decide.", "我们再看一分钟菜单。", "Let me know when you're ready to order.", "您想好了就告诉我。"),
    ],
    pool_ids=["r02", "r05", "r09"], priority=10, min_day=1, min_month=1, periods=[0, 1],
    requires_upgrade=["health_cert"], repeatable=True, cooldown=0, tick="greeting",
    chore=("把用过的碗碟收进后厨，擦干净两张桌子。", "Carry the used bowls back and wipe two tables."))

work_card("rest_repeat_night", "restaurant", "餐馆晚市日常", "Restaurant Dinner Shift",
    "小餐馆的普通晚市：领位、点菜、端菜、收盘子。",
    "An ordinary dinner shift: seat guests, take orders, serve, clear plates.",
    new_specs=[
        ("customer", "Is the dinner rush over? We'd like a table.", "晚市高峰过了吗？我们想要张桌子。", "Please follow me, I'll show you to your table.", "请跟我来，我带您入座。"),
        ("customer", "One more bowl of rice, please.", "再来一碗米饭。", "I'll bring you another bowl of rice.", "我给您再端一碗米饭来。"),
        ("customer", "What's still available this late?", "这么晚还有什么能点的？", "The kitchen is still open for noodles.", "后厨还能做面。"),
    ],
    pool_ids=["r02", "r08", "r15"], priority=10, min_day=1, min_month=1, periods=[2],
    requires_upgrade=["health_cert"], repeatable=True, cooldown=0, tick="greeting",
    chore=("把用过的碗碟收进后厨，擦干净两张桌子。", "Carry the used bowls back and wipe two tables."))

# ---------------------------------------------------------------- 酒吧 (8 cards)
work_card("bar_m01", "bar", "第一次上台", "First Night on Stage",
    "强哥把你领进酒吧后场，Leo 在擦杯子，阿岚在调话筒。",
    "Qiang leads you backstage. Leo is polishing glasses; Alan is tuning the mic.",
    new_specs=[
        ("qiangge", "New guy, can you handle a Friday night?", "新来的，周五晚上顶得住吗？", "Good evening, welcome to the bar.", "晚上好，欢迎来到酒吧。"),
        ("leo", "The band goes on in ten minutes.", "乐队十分钟后上场。", "The live music starts at nine.", "现场演出九点开始。"),
        ("customer", "I'll take a beer, please.", "我要一杯啤酒。", "What can I get you to drink?", "您想喝点什么？"),
    ],
    pool_ids=["b02", "b04", "b12"], priority=100, min_day=5, min_month=1,
    requires_present=["qiangge", "leo", "alan"], tick="greeting",
    reward={"affinity": {"qiangge": 2, "leo": 4, "alan": 5}, "flags": ["bar_hired"]})

work_card("bar_m02", "bar", "Leo的酒", "Leo's Drink",
    "Leo 把一只没有名字的杯子推到你面前，杯沿插着一片橙皮。",
    "Leo slides an unnamed glass toward you, a strip of orange peel on the rim.",
    new_specs=[
        ("leo", "You look like someone who needs a drink. What do you want?", "你看起来需要一杯。想喝什么？", "I'll try whatever you recommend.", "给我来一杯你推荐的。"),
        ("leo", "This one has no name yet.", "这杯还没有名字。", "This one tastes better than I expected.", "这杯比我想的好喝。"),
        ("leo", "You ask a lot of questions for a new hire.", "你一个新人问题还挺多。", "What is the story behind this drink?", "这杯酒背后有什么故事？"),
    ],
    pool_ids=["b09", "b16", "b03"], priority=90, min_day=7, min_month=1,
    requires_flags=["bar_hired"], requires_present=["leo"], tick="secret",
    reward={"affinity": {"leo": 8}, "flags": ["bar_leo_met"]})

work_card("bar_m03", "bar", "阿岚的歌", "Alan's Song",
    "阿岚唱完一首英文歌，台下有人鼓掌，她却先看向你。",
    "Alan finishes an English song. People clap, but she looks at you first.",
    new_specs=[
        ("alan", "That song is over. Did you listen to the words?", "那首歌唱完了。你听歌词了吗？", "I didn't understand every word, but I listened.", "我没有听懂每个词，但我听完了。"),
        ("alan", "The chord in the middle sounds like rain to me.", "中间那个和弦，我听着像下雨。", "The melody felt like rain on a window.", "那段旋律像雨打在窗户上。"),
        ("customer", "Encore! More!", "再来一首！", "Could you sing one more song tonight?", "今晚能再唱一首吗？"),
    ],
    pool_ids=["b06", "b14", "b17"], priority=85, min_day=9, min_month=1,
    requires_flags=["bar_hired"], requires_present=["alan"], tick="silence",
    reward={"affinity": {"alan": 10}, "flags": ["bar_alan_met"]})

work_card("bar_m04", "bar", "占座的常客", "The Regular's Stool",
    "老郑坐在吧台最左边，说那位置他坐了六年。强哥在吧台后看着你。",
    "Old Zheng sits at the leftmost stool. He's been there six years. Qiang watches you from behind the bar.",
    new_specs=[
        ("laozheng", "I've sat in this seat for six years. Who are you?", "这位置我坐了六年，你算老几？", "I'm sorry, this seat is reserved for tonight.", "抱歉，今晚这个位置被预订了。"),
        ("laozheng", "Don't touch my glass.", "别碰我的杯子。", "I can find you another table.", "我可以给您找另一张桌子。"),
        ("qiangge", "He's a pain, but he pays. Handle it.", "他难缠，但给钱。你处理。", "Please keep your voice down near the stage.", "请在舞台附近小声一点。"),
    ],
    pool_ids=["b10", "b13", "b05"], priority=75, min_day=10, min_month=1,
    requires_flags=["bar_hired"], requires_present=["laozheng", "qiangge"], tick="boundary",
    reward={"affinity": {"qiangge": 3}, "flags": ["bar_zheng_conflict"]},
    choices=choice("强哥在吧台后看着你。", "Qiang watches you from behind the bar.", [
        opt("替强哥稳住场子", "Help Qiang hold the room", ["qiang_saved"], {"qiangge": 5}, "强哥哼了一声：“还行。”"),
        opt("甩手不干，离开酒吧", "Walk out and leave the bar", ["qiang_left"], {}, "你把围裙放在吧台上。强哥没拦你。"),
    ]))

work_card("bar_m05", "bar", "她唱了中文", "She Sang in Chinese",
    "阿岚把一张折了角的歌词纸摊在吧台上，说这是她写的，从没唱过。",
    "Alan unfolds a creased lyric sheet on the bar. She wrote it and never sang it.",
    new_specs=[
        ("alan", "I wrote a song in Chinese. I've never sung it.", "我写了一首中文歌，从没唱过。", "You should sing the song you wrote.", "你应该唱你自己写的歌。"),
        ("alan", "What if it's bad?", "要是写得很差呢？", "I want to hear it in your own language.", "我想听你用自己的语言唱。"),
        ("alan", "Don't laugh at me.", "别笑我。", "Don't laugh at yourself, I'm listening.", "别笑自己，我在听。"),
    ],
    pool_ids=["b03", "b17", "b18"], priority=70, min_day=15, min_month=1,
    requires_flags=["bar_alan_met"], requires_present=["alan"], tick="initiate",
    reward={"affinity": {"alan": 8}, "flags": ["bar_alan_song_talk"]},
    choices=choice("阿岚把歌词纸往你这边推了推。", "Alan pushes the lyric sheet toward you.", [
        opt("请她唱这首中文歌", "Ask her to sing the Chinese song", ["alan_sang"], {"alan": 5}, "阿岚闭上眼睛，唱了第一句。台下安静下来。"),
        opt("告诉她，等她准备好再唱", "Tell her to sing when she's ready", [], {"alan": 2}, "阿岚把歌词折起来，放回了琴箱。"),
    ]))

work_card("bar_m06", "bar", "隔壁铺子", "The Shop Next Door",
    "Leo 说隔壁铺子要转租，押金差最后一笔。他问你，又像在问自己。",
    "Leo says the shop next door is for rent. He's short on the deposit. He asks you, or maybe himself.",
    new_specs=[
        ("leo", "The shop next door is for rent. I don't have enough.", "隔壁铺子要转租，我钱不够。", "You should open your own place.", "你应该开一家自己的店。"),
        ("leo", "I've saved some, but the first month is the hard part.", "我攒了一点，难的是第一个月。", "I can help you with the first month's rent.", "第一个月房租我可以帮你。"),
        ("leo", "Don't say yes if you're going to back out.", "要是会反悔，就别答应。", "Let's make a plan before we sign anything.", "签字之前我们先做个计划。"),
    ],
    pool_ids=["b19", "b15", "b20"], priority=65, min_day=18, min_month=1,
    requires_flags=["bar_leo_met"], requires_present=["leo"], tick="advocate",
    reward={"affinity": {"leo": 8}, "flags": ["bar_leo_shop_talk"]},
    choices=choice("Leo 把两只杯子并排放好，等你开口。", "Leo lines up two glasses and waits.", [
        opt("一起盘下隔壁铺子", "Take the shop next door together", ["leo_shop"], {"leo": 5}, "Leo 把两只杯子并排放好：“那就试试。”"),
        opt("先缓一缓，等存够钱", "Wait until we've saved enough", [], {"leo": 1}, "Leo 把招租电话收进了口袋。"),
    ]))

work_card("bar_m2_01", "bar", "带新人", "Training the New Hire",
    "第二个月，强哥把一个新人塞给你。历史重演，只是这次站在吧台里面的人是你。",
    "In month two, Qiang hands you a rookie. History repeats, with you behind the bar.",
    new_specs=[
        ("qiangge", "Train him. I don't have time to repeat myself.", "你带他。我没空说第二遍。", "Watch me first, then try it yourself.", "先看我做，然后你自己试。"),
        ("rookie", "I'm afraid I'll break a glass.", "我怕打碎杯子。", "It's just a glass. We have more.", "只是个杯子，我们还有。"),
        ("leo", "You're better with the new guy than I was.", "你带新人比我当年强。", "Everyone learns by making a few mistakes.", "谁都是犯几次错才学会的。"),
    ],
    pool_ids=["b04", "b12", "b18"], priority=95, min_day=5, min_month=2,
    requires_present=["qiangge", "leo"], tick="advocate",
    reward={"affinity": {"qiangge": 3, "leo": 2}, "flags": ["m2_bar_apprentice"]})

work_card("bar_repeat", "bar", "周五夜场", "Friday Night Shift",
    "酒吧的普通夜场：擦杯子、点单、结账、送客。",
    "An ordinary night at the bar: polish glasses, take orders, close tabs, say goodnight.",
    new_specs=[
        ("customer", "It's crowded tonight. Can I get a beer?", "今晚人真多，能来杯啤酒吗？", "Good evening! It's busy, but I'll be right with you.", "晚上好！今晚人多，我马上来。"),
        ("customer", "Can we pay separately?", "我们能分开付吗？", "Would you like to close your tab now?", "现在结账吗？"),
        ("customer", "The music is too loud.", "音乐太吵了。", "I'll ask them to turn it down a little.", "我去请他们把声音调小一点。"),
    ],
    pool_ids=["b02", "b12", "b18"], priority=10, min_day=1, min_month=1, periods=[2],
    repeatable=True, cooldown=0, tick="greeting",
    chore=("把洗好的杯子擦干，按大小摆回架子上。", "Dry the glasses and line them up on the shelf."))

# ---------------------------------------------------------------- 非打工地点剧情/练习卡 (24 cards)
def story_card(cid, venue, title, title_en, summary, summary_en, *, beats_spec, priority=50,
               min_day=1, min_month=1, weekday="any", periods=None,
               requires_present=None, requires_flags=None, requires_affinity=None,
               repeatable=False, cooldown=0, tick="boundary", reward=None, choices=None):
    """beats_spec: list of tuples
    ("narrate", speaker, en, zh)
    ("say", speaker, npc_en, npc_zh, target_en, target_zh)
    """
    beats = []
    speakers = []
    new_texts = []
    for k, spec in enumerate(beats_spec):
        if spec[0] == "narrate":
            _, sp, zh, en = spec
            b = {"type": "narrate", "npc_en": en, "npc_zh": zh}
            b.update(speaker_info(sp))
        else:
            _, sp, npc_en, npc_zh, ten, tzh = spec
            b = make_beat(venue, ten, tzh, npc_en, npc_zh, sp, True, k * 7 + 3, wrong_pool=DISTRACTORS[venue])
            b["learning_id"] = f"{cid}_new{len(new_texts)+1}"
            new_texts.append(ten)
        beats.append(b)
        if b["speaker"] not in speakers:
            speakers.append(b["speaker"])
    rw = {"affinity": {}, "flags": [], "cash_bonus": 0, "energy": 0, "grants_upgrade": []}
    if reward:
        rw.update(reward)
    card = {
        "id": cid, "venue": venue, "title": title, "title_en": title_en,
        "kind": "story", "priority": priority, "repeatable": repeatable, "cooldown": cooldown,
        "min_day": min_day, "min_month": min_month, "weekday": weekday,
        "periods": periods if periods else [],
        "requires_present": requires_present or [],
        "requires_flags": requires_flags or [],
        "forbids_flags": [],
        "requires_affinity": requires_affinity or {},
        "requires_upgrade": [],
        "tick": tick, "characters": speakers,
        "summary": summary, "summary_en": summary_en,
        "learning": {"new": new_texts, "recycle": []},
        "reward": rw,
        "choices": [choices] if choices else [],
        "beats": beats,
    }
    CARDS.append(card)
    return card

# 出租屋 (3)
story_card("home_a01", "home", "周叔的橘子", "Mr. Zhou's Oranges",
    "周叔把一袋橘子放在桌上，袋子还沾着菜市场的泥。",
    "Mr. Zhou sets a bag of oranges on the table, still flecked with market mud.",
    beats_spec=[
        ("narrate", "narrator", "周叔把一袋橘子放在桌上，袋子还沾着菜市场的泥。", "Mr. Zhou sets a bag of oranges on the table, still flecked with market mud."),
        ("say", "zhou", "The room is small, but the bed is clean.", "房间小了点，但床是干净的。", "The room is small, but it's enough for now.", "房间小了点，但暂时够住。"),
        ("say", "zhou", "Take these oranges. Don't be polite.", "橘子拿着，别客气。", "Thank you for the oranges, Mr. Zhou.", "周叔，谢谢您的橘子。"),
        ("say", "zhou", "This building has rules. Pay on time.", "这楼有规矩，房租要按时交。", "I'll keep the place clean, I promise.", "我保证会把屋子保持干净。"),
    ], priority=100, min_day=1, requires_present=["zhou"], tick="greeting",
    reward={"affinity": {"zhou": 5}, "flags": ["home_oranges"]})

story_card("home_a02", "home", "隔壁的小梅", "Xiaomei Next Door",
    "晚上十点，隔壁的门被敲响。小梅站在门口，脸色不好。",
    "At ten at night, the next door opens. Xiaomei stands there, unhappy.",
    beats_spec=[
        ("narrate", "narrator", "晚上十点，隔壁的门被敲响。小梅站在门口，脸色不好。", "At ten at night, the next door opens. Xiaomei stands there, unhappy."),
        ("say", "xiaomei", "Do you know how thin these walls are?", "你知道这墙有多薄吗？", "I'm sorry about the noise last night.", "昨晚吵到你了，对不起。"),
        ("say", "xiaomei", "I have an early shift tomorrow.", "我明天早班。", "Could you turn the music down after ten?", "十点以后能把音乐关小吗？"),
        ("say", "xiaomei", "Fine. Just don't do it again.", "行，别再这样了。", "Let's talk about it calmly.", "我们好好说吧。"),
    ], priority=80, min_day=1, requires_present=["xiaomei"], tick="boundary",
    reward={"affinity": {"xiaomei": 3}, "flags": ["home_neighbor_talk"]})

story_card("home_a03", "home", "房租账单", "The Rent Notice",
    "桌上压着房东的字条：月底前交房租。",
    "A note from the landlord sits on the table: rent due by month's end.",
    beats_spec=[
        ("narrate", "narrator", "房东在桌上留了张字条：月底前交房租。", "The landlord left a note on the table: rent is due by the end of the month."),
        ("say", "narrator", "The rent notice is sitting on the table.", "房租通知就压在桌上。", "I still have a few days before the rent is due.", "离交房租还有几天。"),
        ("say", "narrator", "You count the money in your pocket.", "你数了数口袋里的钱。", "I'm saving as much as I can.", "我在尽量多攒一点。"),
        ("say", "narrator", "The city outside is still loud.", "窗外的城市还响着。", "I won't give up on this month.", "这个月我不会认输。"),
    ], priority=70, min_day=1, tick="boundary",
    reward={"flags": ["home_rent_note"]})

# 菜市场 (3)
story_card("market_a01", "market", "周叔挑鱼", "Mr. Zhou Picks Fish",
    "周叔在鱼摊前弯下腰，教你只看鱼眼不看价签。",
    "Mr. Zhou bends over the fish stall and teaches you to look at the eyes, not the tag.",
    beats_spec=[
        ("narrate", "narrator", "周叔在鱼摊前弯下腰，教你只看鱼眼不看价签。", "Mr. Zhou bends over the fish stall and teaches you to look at the eyes, not the tag."),
        ("say", "zhou", "Come here. A cheap fish can still be fresh.", "过来。便宜的鱼也可能是新鲜的。", "How much is this fish today?", "今天这鱼多少钱？"),
        ("say", "zhou", "Look at the eyes. Don't just look at the price.", "看眼睛，别只看价钱。", "Could you pick a fresh one for me?", "您能帮我挑条新鲜的吗？"),
        ("say", "zhou", "Good. You're learning.", "不错，你在学。", "I'll take the smaller one, thank you.", "我要小一点的，谢谢。"),
    ], priority=90, min_day=2, requires_present=["zhou"], tick="initiate",
    reward={"affinity": {"zhou": 5}, "flags": ["market_fish"]})

story_card("market_a02", "market", "刘婶的菜摊", "Aunt Liu's Stall",
    "刘婶把一把青菜往你面前一放，说今天的菜刚到的。",
    "Aunt Liu drops a bunch of greens in front of you. They just arrived today.",
    beats_spec=[
        ("narrate", "narrator", "刘婶把一把青菜往你面前一放，说今天的菜刚到的。", "Aunt Liu drops a bunch of greens in front of you. They just arrived today."),
        ("say", "liu", "Morning! What do you need?", "早！要点什么？", "What vegetables are good today?", "今天什么菜比较好？"),
        ("say", "liu", "These greens just came in.", "这青菜刚到的。", "Can you give me a better price?", "能便宜一点吗？"),
        ("say", "liu", "Fine, for you. Two bags.", "行，给你算便宜点。两袋。", "I'll take two bags, thank you.", "我要两袋，谢谢。"),
    ], priority=85, min_day=1, requires_present=["liu"], tick="boundary",
    reward={"affinity": {"liu": 4}, "flags": ["market_liu"]})

story_card("market_a03", "market", "便宜的晚饭", "A Cheap Dinner",
    "菜市场快收摊了，摊主开始降价。",
    "The market is closing. Vendors are marking things down.",
    beats_spec=[
        ("narrate", "narrator", "菜市场快收摊了，摊主开始降价。", "The market is closing. Vendors are marking things down."),
        ("say", "vendor", "Last chance! Everything must go.", "最后机会，全部处理！", "I can cook dinner at home tonight.", "今晚我可以自己做饭。"),
        ("say", "vendor", "Three dollars for all of this.", "这些三块钱全拿走。", "Three dollars is enough for vegetables.", "三块钱就够买蔬菜了。"),
        ("say", "vendor", "Take it, take it.", "拿着拿着。", "I'm learning to live on less.", "我在学着用更少的钱生活。"),
    ], priority=70, min_day=1, tick="boundary",
    reward={"flags": ["market_budget"]})

# 公园 (3)
story_card("park_a01", "park", "长椅上的口语", "Speaking on the Bench",
    "公园长椅上，午后的风把树叶吹得沙沙响。",
    "On a park bench, the afternoon wind moves through the leaves.",
    beats_spec=[
        ("narrate", "narrator", "公园长椅上，午后的风把树叶吹得沙沙响。", "On a park bench, the afternoon wind moves through the leaves."),
        ("say", "customer", "Nice day, isn't it?", "天气不错，是吧？", "Do you mind if I sit here?", "您介意我坐这儿吗？"),
        ("say", "customer", "You have an accent. Where are you from?", "你口音不像本地人，从哪儿来的？", "I'm practicing English for my job.", "我在为工作练英语。"),
        ("say", "customer", "Not bad. Keep going.", "不错，继续。", "Could we talk for a few minutes?", "我们能聊几分钟吗？"),
    ], priority=80, min_day=1, tick="greeting",
    reward={"flags": ["park_practice"]})

story_card("park_a02", "park", "阿岚的狗", "Alan's Dog",
    "阿岚蹲在草地边，一只瘦狗靠在她脚边。",
    "Alan crouches by the grass. A thin dog leans against her leg.",
    beats_spec=[
        ("narrate", "narrator", "阿岚蹲在草地边，一只瘦狗靠在她脚边。", "Alan crouches by the grass. A thin dog leans against her leg."),
        ("say", "alan", "He doesn't come to strangers. Usually.", "它不亲近生人。一般不来。", "Your dog seems happy to see me.", "你的狗好像挺喜欢我。"),
        ("say", "alan", "I found him near the old station.", "我在老车站附近捡到它的。", "What's his name?", "它叫什么名字？"),
        ("say", "alan", "He follows me. I never call him.", "它自己跟着我。我从来没叫过它。", "He follows you everywhere, doesn't he?", "它到哪儿都跟着你，对吧？"),
    ], priority=80, min_day=1, requires_present=["alan"], tick="secret",
    reward={"affinity": {"alan": 5}, "flags": ["park_alan_dog"]})

story_card("park_a03", "park", "林的车票", "Lin's Ticket",
    "林把一张去外地的车票放在长椅上，手一直没松开。",
    "Lin sets a ticket to another city on the bench, still holding it.",
    beats_spec=[
        ("narrate", "narrator", "林把一张去外地的车票放在长椅上，手一直没松开。", "Lin sets a ticket to another city on the bench, still holding it."),
        ("say", "lin", "There's a job in another city. The ticket is for Sunday.", "外地有个工作，票是周日的。", "You don't have to leave if you don't want to.", "如果你不想走，不必逼自己走。"),
        ("say", "lin", "I don't know if I want to go.", "我也不知道自己想不想走。", "I would miss you if you went.", "如果你走了，我会想你的。"),
        ("say", "lin", "If you told me to stay, I might listen.", "你要是让我留下，我可能会听。", "Whatever you choose, I'll be here.", "不管你选什么，我都在。"),
    ], priority=100, min_day=14, min_month=1, requires_present=["lin"], tick="initiate",
    reward={"affinity": {"lin": 8}, "flags": ["park_lin_ticket"]},
    choices=choice("林的手还按在车票上。", "Lin's hand is still on the ticket.", [
        opt("告诉她：别走", "Tell her not to go", ["lin_stayed"], {"lin": 10}, "林把票对折，放回口袋：“那我再想想。”"),
        opt("祝她一路顺风", "Wish her a safe trip", ["lin_left"], {"lin": 5}, "林点点头，把票收进了包里。"),
    ]))

# 社区中心 (3)
story_card("community_a01", "community", "免费口语角", "The Free Speaking Corner",
    "社区中心的活动室里摆着几把折叠椅，黑板上写着“Speaking Corner”。",
    "Folding chairs fill the community room. The board reads 'Speaking Corner'.",
    beats_spec=[
        ("narrate", "narrator", "社区中心的活动室里摆着几把折叠椅，黑板上写着“Speaking Corner”。", "Folding chairs fill the community room. The board reads 'Speaking Corner'."),
        ("say", "xiaoxu", "Welcome! Is this your first time here?", "欢迎！第一次来吗？", "Hello, I'd like to join the speaking corner.", "你好，我想参加口语角。"),
        ("say", "xiaoxu", "Don't worry. Everyone makes mistakes.", "别担心，谁都会说错。", "I'm a little nervous, but I'll try.", "我有点紧张，但我会试试。"),
        ("say", "xiaoxu", "What topic do you want today?", "今天想练什么话题？", "Can we practice ordering food today?", "今天能练习点餐吗？"),
    ], priority=90, min_day=1, requires_present=["xiaoxu"], tick="greeting",
    reward={"affinity": {"xiaoxu": 4}, "flags": ["community_join"]})

story_card("community_a02", "community", "Mr. Hale 的三句话", "Three Sentences from Mr. Hale",
    "退休教师 Mr. Hale 说话很快，小徐在旁边偷笑。",
    "Retired teacher Mr. Hale speaks fast. Xiao Xu hides a smile.",
    beats_spec=[
        ("narrate", "narrator", "退休教师 Mr. Hale 说话很快，小徐在旁边偷笑。", "Retired teacher Mr. Hale speaks fast. Xiao Xu hides a smile."),
        ("say", "xiaoxu", "Mr. Hale speaks very fast, doesn't he?", "Mr. Hale 说话很快，是吧？", "Could you say that again more slowly?", "您能再说慢一点吗？"),
        ("say", "mr_hale", "So you mean you want to improve your speaking.", "所以你是想提高口语。", "I think I understand what you mean.", "我想我明白您的意思了。"),
        ("say", "xiaoxu", "He corrected your sentence. Don't take it badly.", "他纠正了你的句子，别往心里去。", "Thank you for correcting me.", "谢谢您纠正我。"),
    ], priority=80, min_day=4, requires_flags=["community_join"], requires_present=["xiaoxu"], tick="silence",
    reward={"affinity": {"xiaoxu": 3}, "flags": ["community_hale"]})

story_card("community_a03", "community", "公告栏的课程", "The Notice Board",
    "社区中心的公告栏上贴着一张晚间课程表。",
    "An evening class schedule is pinned to the community notice board.",
    beats_spec=[
        ("narrate", "narrator", "社区中心的公告栏上贴着一张晚间课程表。", "An evening class schedule is pinned to the community notice board."),
        ("say", "narrator", "The course list is pinned under the glass.", "课程表压在玻璃下面。", "Is the evening class still open?", "晚间课程还能报名吗？"),
        ("say", "narrator", "The small print says the class is limited to twelve people.", "小字写着：限十二人。", "How much does the course cost?", "这门课多少钱？"),
        ("say", "narrator", "A woman at the desk smiles and points to the sign-up sheet.", "前台的女人笑了笑，指了指报名表。", "I'll come back after work.", "我下班后再来。"),
    ], priority=70, min_day=1, tick="boundary",
    reward={"flags": ["community_course_seen"]})

# 公交总站 (3)
story_card("bus_a01", "bus_station", "问路", "Asking the Way",
    "候车厅的线路图前，你找不到去市中心的车。",
    "In front of the route map, you can't find the bus downtown.",
    beats_spec=[
        ("narrate", "narrator", "候车厅的线路图前，你找不到去市中心的车。", "In front of the route map, you can't find the bus downtown."),
        ("say", "staff", "You look lost. Where are you going?", "你好像迷路了，要去哪儿？", "Excuse me, which bus goes downtown?", "请问哪路车去市中心？"),
        ("say", "staff", "Number seven. It takes about twenty minutes.", "七路。大概二十分钟。", "How long does it take to get there?", "到那儿要多久？"),
        ("say", "staff", "No problem. Wait by gate two.", "没事，在二号口等。", "Thank you for your help.", "谢谢您的帮助。"),
    ], priority=80, min_day=1, tick="greeting",
    reward={"flags": ["bus_asked"]})

story_card("bus_a02", "bus_station", "老马的末班车", "Lao Ma's Last Bus",
    "老马把车停在二号口，车门开着，车灯照着空荡荡的站台。",
    "Lao Ma parks at gate two, doors open, headlights on the empty platform.",
    beats_spec=[
        ("narrate", "narrator", "老马把车停在二号口，车门开着，车灯照着空荡荡的站台。", "Lao Ma parks at gate two, doors open, headlights on the empty platform."),
        ("say", "laoma", "Last bus tonight. Where to?", "今晚最后一班。去哪儿？", "Is this the last bus tonight?", "这是今晚最后一班车吗？"),
        ("say", "laoma", "Better call home. We arrive late.", "给家里打个电话吧，到得晚。", "I need to get home before midnight.", "我得在午夜前到家。"),
        ("say", "laoma", "Sit down. I drive slowly.", "坐稳，我开得慢。", "I'll be careful on the road.", "路上我会小心的。"),
    ], priority=85, min_day=1, requires_present=["laoma"], tick="greeting",
    reward={"affinity": {"laoma": 4}, "flags": ["bus_laoma"]})

story_card("bus_a03", "bus_station", "末班车之前", "Before the Last Bus",
    "候车厅的钟指向十点半。你手里攥着一张车票。",
    "The station clock reads ten thirty. A ticket is crumpled in your hand.",
    beats_spec=[
        ("narrate", "narrator", "候车厅的钟指向十点半。你手里攥着一张车票。", "The station clock reads ten thirty. A ticket is crumpled in your hand."),
        ("say", "narrator", "The ticket in your hand is for tomorrow morning.", "你手里那张票，是明天早上的。", "I don't know if I should stay in this city.", "我不知道该不该留在这座城市。"),
        ("say", "narrator", "The last bus is waiting at gate two.", "末班车停在二号口。", "I have a ticket for tomorrow morning.", "我有一张明天早上的车票。"),
        ("say", "narrator", "Nobody is telling you what to do.", "没有人告诉你该怎么选。", "I want to say goodbye before I go.", "走之前我想好好道别。"),
    ], priority=100, min_day=18, min_month=1, tick="initiate",
    reward={"flags": ["bus_ticket"]},
    choices=choice("末班车的门还开着。", "The last bus door is still open.", [
        opt("留下来，再试一个月", "Stay and try one more month", ["player_stayed"], {}, "你把车票折好，放回了口袋。"),
        opt("上车，离开这座城市", "Get on and leave this city", ["player_left"], {}, "车门关上。城市的灯从窗边一格一格退后。"),
    ]))

# 图书馆 (3)
story_card("library_a01", "library", "小唐的真题", "Xiaotang's Test Papers",
    "图书馆靠窗的位置堆着三本真题，小唐正小声道歉。",
    "Three test books sit by the window. Xiaotang is apologizing under her breath.",
    beats_spec=[
        ("narrate", "narrator", "图书馆靠窗的位置堆着三本真题，小唐正小声道歉。", "Three test books sit by the window. Xiaotang is apologizing under her breath."),
        ("say", "xiaotang", "Excuse me... is this seat taken?", "不好意思……这个位置有人吗？", "Is this seat taken?", "这个位置有人吗？"),
        ("say", "xiaotang", "I'm preparing for the IELTS. Again.", "我在准备雅思，又一次。", "I'm preparing for the same test.", "我也在准备同一个考试。"),
        ("say", "xiaotang", "Would you practice with me? Just five minutes.", "你能陪我练一会儿吗？就五分钟。", "Would you like to practice together?", "要不要一起练？"),
    ], priority=90, min_day=2, requires_present=["xiaotang"], tick="greeting",
    reward={"affinity": {"xiaotang": 5}, "flags": ["library_xiaotang"]})

story_card("library_a02", "library", "续借", "Renewing a Book",
    "还书箱旁边的管理员抬头看了你一眼。",
    "The librarian looks up from the returns bin.",
    beats_spec=[
        ("narrate", "narrator", "还书箱旁边的管理员抬头看了你一眼。", "The librarian looks up from the returns bin."),
        ("say", "librarian", "That book is due tomorrow.", "那本书明天到期。", "I'd like to renew this book, please.", "我想续借这本书。"),
        ("say", "librarian", "You can keep it for another two weeks.", "可以再续两周。", "How many days can I keep it?", "我可以借多少天？"),
        ("say", "librarian", "Just bring it back before Friday.", "周五前还回来就行。", "I'll return it before Friday.", "我周五前一定还。"),
    ], priority=70, min_day=1, tick="greeting",
    reward={"flags": ["library_renewed"]})

story_card("library_a03", "library", "安静的角落", "A Quiet Corner",
    "你在书架间找不到想找的那本书。",
    "You can't find the book you want between the shelves.",
    beats_spec=[
        ("narrate", "narrator", "你在书架间找不到想找的那本书。", "You can't find the book you want between the shelves."),
        ("say", "librarian", "Are you looking for something?", "在找什么吗？", "I'm looking for a book about cities.", "我在找一本关于城市的书。"),
        ("say", "librarian", "Third floor, near the window.", "三楼，靠窗。", "Could you show me where it is?", "您能指给我在哪儿吗？"),
        ("say", "narrator", "You walk past a reading room full of people.", "你路过一间坐满人的阅览室。", "I'll keep my voice down.", "我会小声的。"),
    ], priority=70, min_day=3, tick="boundary",
    reward={"flags": ["library_quiet"]})

# 电影院 (3)
story_card("cinema_a01", "cinema", "小周的检票口", "Xiao Zhou's Ticket Gate",
    "小周站在检票口，手里拿着打孔器，身后是散场的人群。",
    "Xiao Zhou stands at the ticket gate with a hole punch, the crowd leaving behind him.",
    beats_spec=[
        ("narrate", "narrator", "小周站在检票口，手里拿着打孔器，身后是散场的人群。", "Xiao Zhou stands at the ticket gate with a hole punch, the crowd leaving behind him."),
        ("say", "xiaozhou", "Next, please. Which show?", "下一位。哪一场？", "One ticket for the eight o'clock show, please.", "八点那场，一张票。"),
        ("say", "xiaozhou", "Seats in the middle are the best.", "中间的位置最好。", "Which row is the best view?", "哪一排视角最好？"),
        ("say", "xiaozhou", "Screen three, on your left.", "三号厅，左边。", "Thank you, enjoy your evening.", "谢谢，祝你今晚愉快。"),
    ], priority=90, min_day=1, requires_present=["xiaozhou"], tick="greeting",
    reward={"affinity": {"xiaozhou": 4}, "flags": ["cinema_zhou"]})

story_card("cinema_a02", "cinema", "独自看电影", "Going to the Movies Alone",
    "售票窗口前排着两对情侣，你一个人。",
    "Two couples wait at the ticket window. You are alone.",
    beats_spec=[
        ("narrate", "narrator", "售票窗口前排着两对情侣，你一个人。", "Two couples wait at the ticket window. You are alone."),
        ("say", "staff", "Just one?", "就一位？", "I'd like a ticket for one, please.", "我要一张票。"),
        ("say", "staff", "The new film has good reviews.", "新片评价不错。", "I heard this film is very good.", "听说这部电影不错。"),
        ("say", "staff", "Are you sure you want to sit alone?", "你确定要一个人坐吗？", "I don't mind going alone.", "我不介意一个人看。"),
    ], priority=80, min_day=1, tick="boundary",
    reward={"flags": ["cinema_solo"]})

story_card("cinema_a03", "cinema", "周末场", "Weekend Show",
    "周六晚上的电影院挤满了人，爆米花的甜味飘到走廊。",
    "The cinema is packed on Saturday night. The smell of popcorn drifts into the hall.",
    beats_spec=[
        ("narrate", "narrator", "周六晚上的电影院挤满了人，爆米花的甜味飘到走廊。", "The cinema is packed on Saturday night. The smell of popcorn drifts into the hall."),
        ("say", "staff", "Saturday night is always busy.", "周六晚上总是很忙。", "Two tickets for Saturday evening, please.", "周六晚上两张票。"),
        ("say", "staff", "Anything from the snack bar?", "小吃部要点什么吗？", "Two large popcorns, please.", "两份大份爆米花。"),
        ("narrate", "narrator", "离开场还有十分钟，你拿着两桶爆米花。", "Ten minutes to showtime. You hold two buckets of popcorn."),
        ("say", "narrator", "The hallway leads to screen six.", "走廊尽头是六号厅。", "I'll wait in front of the screen.", "我在银幕前等。"),
    ], priority=70, min_day=5, tick="initiate",
    reward={"flags": ["cinema_date"]})

# 医院 (3)
story_card("hospital_a01", "hospital", "办健康证", "The Health Certificate",
    "挂号窗口前排着三个人，消毒水味道很淡。",
    "Three people wait at the registration window. The smell of disinfectant is faint.",
    beats_spec=[
        ("narrate", "narrator", "挂号窗口前排着三个人，消毒水味道很淡。", "Three people wait at the registration window. The smell of disinfectant is faint."),
        ("say", "he", "What can I do for you today?", "今天办什么？", "I'm here for a health certificate.", "我来办健康证。"),
        ("say", "he", "Which kind of job is it for?", "是做什么工作的？", "I need it for a restaurant job.", "餐饮店工作需要。"),
        ("say", "he", "Come back in three days for the result.", "三天后来拿结果。", "When will the result be ready?", "结果什么时候出来？"),
    ], priority=100, min_day=1, requires_present=["he"], tick="boundary",
    reward={"affinity": {"he": 4}, "flags": ["hospital_check"], "grants_upgrade": ["health_cert"]})

story_card("hospital_a02", "hospital", "何护士长的提醒", "Head Nurse He's Advice",
    "候诊区的灯很白，你坐在塑料椅上打了个哈欠。",
    "The waiting room lights are white. You yawn on a plastic chair.",
    beats_spec=[
        ("narrate", "narrator", "候诊区的灯很白，你坐在塑料椅上打了个哈欠。", "The waiting room lights are white. You yawn on a plastic chair."),
        ("say", "he", "You look tired. Are you sleeping enough?", "你看起来很累，睡够了吗？", "I've been feeling tired lately.", "我最近总觉得累。"),
        ("say", "he", "Rest is not laziness. It's part of the job.", "休息不是偷懒，是工作的一部分。", "Could you tell me how to rest better?", "能告诉我怎么更好地休息吗？"),
        ("say", "he", "Eat something warm. Go to bed earlier.", "吃点热的，早点睡。", "Thank you, I'll take care of myself.", "谢谢，我会照顾好自己。"),
    ], priority=80, min_day=3, requires_present=["he"], tick="boundary",
    reward={"affinity": {"he": 4}, "flags": ["hospital_rest"], "energy": 10})

story_card("hospital_a03", "hospital", "复查结果", "Test Results",
    "检验科门口的叫号屏跳到了你的号码。",
    "The queue screen at the lab calls your number.",
    beats_spec=[
        ("narrate", "narrator", "检验科门口的叫号屏跳到了你的号码。", "The queue screen at the lab calls your number."),
        ("say", "nurse", "Name and date of birth, please.", "请说一下姓名和出生日期。", "I'm here to pick up my test results.", "我来拿检查结果。"),
        ("say", "nurse", "The doctor is with a patient. Please wait.", "医生在看病人，请稍等。", "Is the doctor available this afternoon?", "医生今天下午有空吗？"),
        ("say", "nurse", "Everything looks normal. Take care.", "结果都正常，注意身体。", "Thank you, that's a relief.", "谢谢，我放心了。"),
    ], priority=60, min_day=5, tick="boundary",
    reward={"flags": ["hospital_followup"], "energy": 5})

# ---------------------------------------------------------------- 对话包 (100)
# (venue, tag, speaker, en, zh, min_day)
PACKS_RAW = [
    # 咖啡店 17
    ("cafe", "regular", "customer", "The usual oat latte, please. You remembered.", "老样子，燕麦拿铁。你记住了。", 1),
    ("cafe", "regular", "customer", "Morning! It's colder than yesterday.", "早上好！今天比昨天冷。", 1),
    ("cafe", "regular", "customer", "Keep the change. You look tired.", "不用找了。你看起来挺累。", 1),
    ("cafe", "regular", "customer", "One flat white, less sugar, like last time.", "一杯澳白，少糖，和上次一样。", 1),
    ("cafe", "busy", "customer", "Sorry, I'm late! Can I still order?", "抱歉我迟到了！还能点吗？", 1),
    ("cafe", "busy", "customer", "Two coffees to go, quickly please!", "两杯咖啡带走，快点！", 1),
    ("cafe", "slow", "customer", "It's quiet today. Where is everyone?", "今天真安静，人都去哪儿了？", 1),
    ("cafe", "rain", "customer", "Rain again. I'll stay here a little longer.", "又下雨了，我在这儿多坐会儿。", 1),
    ("cafe", "slow", "customer", "It's quiet today. Even the machine sounds sleepy.", "今天真安静，连机器都像没睡醒。", 1),
    ("cafe", "low_aff", "customer", "This coffee is cold again. Are you new?", "这咖啡又是凉的。你是新来的吧？", 1),
    ("cafe", "low_aff", "customer", "I asked for no sugar. Can you hear me?", "我说了不要糖。你听得见吗？", 1),
    ("cafe", "special", "lin", "I put a ticket in my pocket. Don't ask me why.", "我口袋里放了张车票。别问我为什么。", 12),
    ("cafe", "special", "fang", "The rent for this shop goes up next month.", "这店下个月房租要涨。", 10),
    ("cafe", "special", "chen", "I read my draft again. It's worse than I thought.", "我又读了一遍稿子，比我想的还差。", 8),
    ("cafe", "special", "lin", "The dog in my building is sick. I don't know what to do.", "楼里那只狗病了，我不知道怎么办。", 14),
    ("cafe", "special", "fang", "You ask why I keep this shop? I don't know anymore.", "你问我为什么还撑着这店？我自己也不知道了。", 16),
    ("cafe", "special", "customer", "The power went out on the whole street last night.", "昨晚整条街都停电了。", 7),
    # 便利店 15
    ("convenience", "regular", "customer", "Evening. The usual iced tea, please.", "晚上好，老样子，冰茶。", 1),
    ("convenience", "regular", "customer", "You're on nights again? Take care of yourself.", "你又上夜班？注意身体。", 1),
    ("convenience", "regular", "customer", "I got paid today. Give me two of these.", "今天发工资了，这个给我来两个。", 1),
    ("convenience", "busy", "customer", "Where is the queue? It's all the way outside!", "队伍排到哪儿了？都排到门外了！", 1),
    ("convenience", "busy", "customer", "Do you have more hot food in the back?", "后面还有热食吗？", 1),
    ("convenience", "busy", "customer", "Can you check the price on this? It's wrong.", "能查一下这个价格吗？标错了。", 1),
    ("convenience", "slow", "customer", "It's so quiet at this hour. Even the fridge is loud.", "这个点真安静，连冰箱都显得吵。", 1),
    ("convenience", "low_aff", "customer", "You gave me the wrong change. Count again.", "你找错钱了，再数一遍。", 1),
    ("convenience", "low_aff", "customer", "Why is this store always out of everything?", "这店怎么老是什么都缺货？", 1),
    ("convenience", "special", "wang", "My daughter drew a picture for the counter.", "我闺女给收银台画了张画。", 9),
    ("convenience", "special", "wang", "The owner says the rent is going up next month.", "房东说下个月要涨租。", 12),
    ("convenience", "special", "customer", "A man dropped his wallet by the door. I gave it to the counter.", "有个男的把钱夹掉在门口了，我交给收银台了。", 8),
    ("convenience", "special", "wang", "I'm going to be late tomorrow. My daughter is sick.", "我明天会晚到，闺女病了。", 13),
    ("convenience", "special", "customer", "There's a fight outside the bar again. Be careful going home.", "酒吧门口又有人打架，回家小心点。", 10),
    ("convenience", "special", "wang", "You're better at this job than you think.", "这活你干得比你自己想的好。", 14),
    # 小餐馆 10
    ("restaurant", "regular", "customer", "We'll take the usual table in the corner.", "我们还是坐角落那张老位置。", 1),
    ("restaurant", "regular", "customer", "The beef noodles were good last week. Same again.", "上周的牛肉面不错，再来一份。", 1),
    ("restaurant", "busy", "customer", "Excuse me, we asked for a table ten minutes ago.", "不好意思，我们十分钟前就要桌了。", 1),
    ("restaurant", "busy", "customer", "Where is our food? We're in a hurry.", "我们的菜呢？我们赶时间。", 1),
    ("restaurant", "slow", "customer", "The restaurant is empty tonight. Is it always like this?", "今晚店里真空，一直这样吗？", 1),
    ("restaurant", "rain", "customer", "It's pouring outside. Can we sit away from the door?", "外面下大了，我们能坐离门远点吗？", 1),
    ("restaurant", "low_aff", "customer", "This soup is cold. Are you sure you work here?", "这汤是凉的。你确定你在这儿上班？", 1),
    ("restaurant", "low_aff", "customer", "I asked for no onions. Do you not listen?", "我说了不要葱。你是不听人说话吗？", 1),
    ("restaurant", "special", "chenyi", "The supplier says the beef price will double next week.", "供货商说下周牛肉要翻倍。", 10),
    ("restaurant", "special", "chenyi", "If you keep this up, I might let you handle the evening shift.", "你要是一直这样，晚上那班我想交给你。", 14),
    # 酒吧 11
    ("bar", "regular", "customer", "My seat is free? Good. I'll have the usual.", "我的位置空着？好，老样子。", 1),
    ("bar", "regular", "customer", "The band is better tonight. The singer looks different.", "今晚乐队更好，歌手看起来不一样。", 1),
    ("bar", "busy", "customer", "Three beers and one whiskey, quickly!", "三杯啤酒一杯威士忌，快点！", 1),
    ("bar", "slow", "customer", "A quiet Tuesday. The rain keeps everyone home.", "安静的周二，雨把人都留家里了。", 1),
    ("bar", "rain", "customer", "My coat is soaked. Can I leave it by the door?", "我外套湿透了，能放门边吗？", 1),
    ("bar", "low_aff", "laozheng", "This end of the bar is for regulars. You're new, aren't you?", "吧台这头是给熟客的。你是新来的吧？", 1),
    ("bar", "special", "alan", "I wrote a new verse today. It's in Chinese.", "我今天写了一段新词，是中文的。", 10),
    ("bar", "special", "leo", "The shop next door is empty again. I keep walking past it.", "隔壁铺子又空着了，我总忍不住走过去看。", 12),
    ("bar", "special", "qiangge", "The supplier is pressing me. Don't tell the others.", "供货商在催我，别跟别人说。", 9),
    ("bar", "special", "laozheng", "I've been coming here since before you were born. It's the only place that stayed.", "你出生前我就在这儿喝了。只有这地方没变过。", 12),
    ("bar", "special", "alan", "You listen differently from the others. You don't check your phone.", "你听歌的方式跟别人不一样，你不看手机。", 8),
    # 出租屋 8
    ("home", "regular", "zhou", "The water pipe is fixed. Don't use the hot water for an hour.", "水管修好了，一小时内别用热水。", 1),
    ("home", "slow", "narrator", "The hallway light flickers again.", "走廊的灯又闪了一下。", 1),
    ("home", "slow", "zhou", "I saw you come home late. Did you eat?", "我看你回来得晚，吃饭了吗？", 1),
    ("home", "rain", "narrator", "Rain hits the window. The ceiling leaks in the corner.", "雨打在窗上，天花板角落又渗水了。", 1),
    ("home", "low_aff", "xiaomei", "Who keeps walking in the hallway at midnight?", "谁半夜十二点还在走廊里走来走去？", 1),
    ("home", "special", "zhou", "My son called from abroad. He says he'll visit next year.", "我儿子从国外打电话来，说明年回来看我。", 10),
    ("home", "special", "xiaomei", "Sorry about last night. I had a bad day.", "昨晚对不起，我那天心情很差。", 8),
    ("home", "special", "narrator", "A letter from the landlord slides under the door.", "门缝里塞进来一封房东的信。", 7),
    # 公园 8
    ("park", "regular", "customer", "The old men are playing chess again. They argue every game.", "那几位老人又在下棋，每盘都吵。", 1),
    ("park", "regular", "customer", "The dog by the lake finally let me pet him.", "湖边那只狗终于让我摸了。", 1),
    ("park", "slow", "narrator", "The fountain is off today. The park sounds empty.", "今天喷泉没开，公园显得空。", 1),
    ("park", "slow", "customer", "I come here every afternoon. It's the only place I can sit still.", "我每天下午都来，只有这儿能坐得住。", 1),
    ("park", "slow", "narrator", "Leaves gather around the bench.", "落叶堆在长椅边。", 1),
    ("park", "low_aff", "customer", "Watch where you're walking. That's my dog's water.", "看着点路，那是给我狗喝的水。", 1),
    ("park", "special", "alan", "I sang here once, before I ever stood on a stage.", "我以前在这儿唱过，在还没上过台之前。", 12),
    ("park", "special", "lin", "I used to bring bread here. The dog knew my footsteps.", "我以前常带面包来，那狗认得我的脚步声。", 12),
    # 图书馆 7
    ("library", "regular", "xiaotang", "You're here again. Want to share the table?", "你又来了，要一起坐吗？", 1),
    ("library", "busy", "librarian", "Sorry, the study room is full. You'll have to wait for a seat.", "抱歉，自习室满了，得等位置。", 1),
    ("library", "slow", "narrator", "The library is almost empty. The clock ticks loudly.", "图书馆几乎空了，钟声很响。", 1),
    ("library", "slow", "librarian", "People think libraries are quiet. Mostly they're just tired.", "大家以为图书馆很安静，其实只是都累了。", 1),
    ("library", "rain", "narrator", "Rain streaks down the tall windows. Someone left an umbrella by the door.", "雨顺着高窗流下来，门口有人落了一把伞。", 1),
    ("library", "special", "xiaotang", "I got a 4.5 last time. I don't know if I can do this.", "我上次考了 4.5，我不知道自己还行不行。", 10),
    ("library", "special", "librarian", "The book you borrowed last month has a waiting list now.", "你上个月借的那本书，现在有人排队等。", 7),
    # 医院 6
    ("hospital", "regular", "he", "Back for your results? Sit down. It won't take long.", "来拿结果？坐吧，不会太久。", 1),
    ("hospital", "busy", "nurse", "Please fill out this form and wait for your number.", "请填这张表，等叫号。", 1),
    ("hospital", "busy", "narrator", "The waiting room is full. A child cries in the corner.", "候诊室满了，角落里有孩子在哭。", 1),
    ("hospital", "slow", "narrator", "The corridor is quiet. The vending machine hums.", "走廊很安静，自动售货机嗡嗡响。", 1),
    ("hospital", "low_aff", "nurse", "You missed your appointment last week. We can't hold the slot forever.", "你上周没来，我们不能一直给你留号。", 1),
    ("hospital", "special", "he", "Your results are normal. But you need to sleep more.", "结果正常，但你需要多睡觉。", 8),
    # 电影院 5
    ("cinema", "regular", "xiaozhou", "Row six, middle. I saved it for you.", "六排中间，我给你留着。", 1),
    ("cinema", "busy", "staff", "The eight o'clock show is sold out. The late show still has seats.", "八点那场满了，晚场还有座。", 1),
    ("cinema", "slow", "narrator", "The lobby is empty between shows. The popcorn machine is silent.", "两场之间大厅空了，爆米花机安静下来。", 1),
    ("cinema", "rain", "staff", "It's raining outside. Stay for the next show?", "外面下雨了，再看一场？", 1),
    ("cinema", "special", "xiaozhou", "I watched a film alone for the first time. It wasn't bad.", "我第一次一个人看了场电影，还不错。", 9),
    # 菜市场 5
    ("market", "regular", "liu", "You're early today. The good tomatoes are on the left.", "今天来得早，好西红柿在左边。", 1),
    ("market", "busy", "vendor", "Two for five! Last bag! Move fast!", "两样五块！最后一袋！快点！", 1),
    ("market", "slow", "vendor", "Afternoon is slow. We clean and wait for the evening crowd.", "下午慢，我们收拾收拾，等傍晚的人。", 1),
    ("market", "rain", "vendor", "Rain makes the fish cheaper. Nobody wants to carry it home.", "下雨鱼便宜，谁也不愿意拎回家。", 1),
    ("market", "special", "liu", "The stall rent is going up. Half the sellers are leaving.", "摊位费要涨了，一半人都想走。", 10),
    # 公交总站 4
    ("bus_station", "regular", "laoma", "Same time tomorrow? Sit near the front, I'll wake you.", "明天还是这个点？坐前面，我叫你。", 1),
    ("bus_station", "busy", "staff", "Stand back from the line! The bus is coming in.", "请退到线后！车要进站了。", 1),
    ("bus_station", "slow", "narrator", "The last bus idles at gate two. The station is nearly empty.", "末班车在二号口怠速，车站几乎空了。", 1),
    ("bus_station", "low_aff", "customer", "Watch your bag. This station isn't as safe as it looks.", "看好包，这车站没看起来那么安全。", 1),
    # 社区中心 4
    ("community", "regular", "xiaoxu", "You came back! We're practicing introductions today.", "你回来了！今天我们练自我介绍。", 1),
    ("community", "slow", "narrator", "The community center is quiet. A radio plays in the office.", "社区中心很安静，办公室里有收音机声。", 1),
    ("community", "rain", "xiaoxu", "Rainy days are quiet here. Fewer people come out.", "下雨天这里很安静，出来的人少。", 1),
    ("community", "special", "narrator", "A new notice goes up on the board: free evening classes, limited seats.", "公告栏贴出新通知：晚间免费课程，名额有限。", 7),
]

LOCATION_PERIODS = {loc["id"]: list(loc["periods"]) for loc in LOCATIONS}

# 已有对话包里明显带有时段指向的条目：(保留原编号)
EXISTING_PACK_PERIODS = {
    2: [0],          # Morning!
    7: [1],          # quiet afternoon
    9: [1],          # quiet afternoon
    17: [0],         # last night
    18: [2],         # Evening.
    19: [2],         # on nights again
    24: [2],         # quiet at this hour
    31: [2],         # outside the bar at night
    36: [0, 1],      # in a hurry (lunch)
    37: [2],         # empty tonight
    55: [2],         # hallway light at night
    56: [2],         # come home late
    58: [2],         # midnight
    65: [1],         # every afternoon
    72: [1],         # library almost empty
    79: [0],         # waiting room full (morning clinic)
    80: [1],         # quiet afternoon corridor
    84: [2],         # eight o'clock show / late show
    88: [0],         # You're early today
    90: [1],         # Afternoon is slow
    95: [2],         # last bus
}

# 新增时段专属话题：(venue, tag, speaker, en, zh, min_day, periods)
NEW_PACKS = [
    # 咖啡店 [0, 1]
    ("cafe", "regular", "customer", "Morning! One black coffee and a croissant, please.", "早上好！一杯黑咖啡和一个可颂。", 1, [0]),
    ("cafe", "regular", "customer", "The 8:15 bus was late again. I barely made it.", "八点一刻那班公交又晚了，我差点迟到。", 1, [0]),
    ("cafe", "slow", "customer", "The afternoon is always slower here.", "下午这里总是慢一些。", 1, [1]),
    ("cafe", "regular", "customer", "An iced latte, please. It's warm today.", "一杯冰拿铁，今天挺热的。", 1, [1]),
    # 便利店 [0, 1, 2]
    ("convenience", "busy", "customer", "One hot coffee and a steamed bun, please.", "一杯热咖啡和一个包子。", 1, [0]),
    ("convenience", "regular", "customer", "I'm running late for the bus. Just this sandwich.", "我赶公交，只要这个三明治。", 1, [0]),
    ("convenience", "slow", "customer", "It's too hot for hot food. I'll take an ice cream.", "太热了，不想吃热的，来个冰淇淋。", 1, [1]),
    ("convenience", "regular", "customer", "After school, the kids always clean out the snacks.", "一放学，孩子们就把零食买空。", 1, [1]),
    ("convenience", "slow", "customer", "One iced tea and a pack of gum, please. It's late.", "一杯冰茶和一包口香糖。这么晚了。", 1, [2]),
    ("convenience", "regular", "customer", "The last bus has gone. I'm grabbing something quick.", "末班车走了，我随便买点。", 1, [2]),
    # 小餐馆 [0, 1, 2]
    ("restaurant", "regular", "customer", "One congee and two fried buns, please.", "一碗粥两个煎包。", 1, [0]),
    ("restaurant", "regular", "customer", "Is breakfast still being served?", "还供应早餐吗？", 1, [0]),
    ("restaurant", "slow", "customer", "A late lunch for one. Is the kitchen still open?", "一个人来吃顿晚午饭，后厨还开吗？", 1, [1]),
    ("restaurant", "slow", "customer", "The afternoon is quieter than lunchtime.", "下午比午市清静多了。", 1, [1]),
    ("restaurant", "busy", "customer", "Is the dinner rush over? We'd like a table.", "晚市高峰过了吗？我们想要张桌子。", 1, [2]),
    ("restaurant", "busy", "customer", "What's still available this late?", "这么晚还有什么能点的？", 1, [2]),
    # 出租屋 [0, 1, 2]
    ("home", "slow", "narrator", "The kettle clicks in the kitchen.", "厨房里的水壶咔哒一声跳了。", 1, [0]),
    ("home", "regular", "zhou", "Morning. Did the hot water come back?", "早啊，热水来了没？", 1, [0]),
    ("home", "slow", "narrator", "The afternoon sun falls across the hallway.", "下午的阳光斜斜照进走廊。", 1, [1]),
    ("home", "slow", "narrator", "The afternoon hallway is quiet today.", "下午的走廊今天很安静。", 1, [1]),
    ("home", "slow", "narrator", "The building settles into the night.", "整栋楼沉进夜色里。", 1, [2]),
    ("home", "regular", "zhou", "Late again? Lock the door when you come in.", "又这么晚？回来记得锁门。", 1, [2]),
    # 公园 [0, 1]
    ("park", "regular", "customer", "The morning walkers take the whole path.", "早起遛弯的人把路都占了。", 1, [0]),
    ("park", "slow", "narrator", "Morning mist hangs over the fountain.", "晨雾罩在喷泉上。", 1, [0]),
    ("park", "regular", "customer", "It's warmer in the afternoon. Let's sit on the grass.", "下午暖和，我们坐草地上吧。", 1, [1]),
    ("park", "slow", "narrator", "The afternoon light stretches across the benches.", "午后的光拉长了长椅的影子。", 1, [1]),
    # 图书馆 [0, 1]
    ("library", "busy", "narrator", "The morning study room fills up fast.", "早上的自习室很快坐满。", 1, [0]),
    ("library", "regular", "librarian", "The new books arrived this morning.", "新书今天上午到了。", 1, [0]),
    ("library", "slow", "librarian", "Afternoon is the quietest time to study here.", "下午是这里最安静的学习时段。", 1, [1]),
    ("library", "slow", "narrator", "The afternoon sun warms the reading room.", "下午的阳光把阅览室晒暖了。", 1, [1]),
    # 医院 [0, 1]
    ("hospital", "busy", "nurse", "Morning clinic is busy. Please take a number.", "上午门诊忙，请先取号。", 1, [0]),
    ("hospital", "regular", "he", "Morning reports first, tests after.", "上午先看报告，后面再检查。", 1, [0]),
    ("hospital", "slow", "he", "Afternoon results are in. Take a seat.", "下午结果出来了，先坐。", 1, [1]),
    ("hospital", "slow", "narrator", "The afternoon corridor smells of disinfectant.", "下午的走廊里满是消毒水味。", 1, [1]),
    # 电影院 [1, 2]
    ("cinema", "busy", "staff", "The afternoon show is half empty. Pick any seat.", "下午场人不多，随便坐。", 1, [1]),
    ("cinema", "slow", "narrator", "The afternoon lobby is bright and quiet.", "下午的大厅明亮又安静。", 1, [1]),
    ("cinema", "busy", "staff", "The last show starts at ten. Don't miss the credits.", "最后一场十点开始，字幕别错过。", 1, [2]),
    ("cinema", "regular", "customer", "The night show is packed tonight.", "今晚夜场满座了。", 1, [2]),
    # 菜市场 [0, 1]
    ("market", "busy", "vendor", "Morning vegetables are the freshest. Pick fast!", "早上的菜最新鲜，快点挑！", 1, [0]),
    ("market", "regular", "customer", "I come early before the good fish are gone.", "我赶早来，怕好鱼卖完。", 1, [0]),
    ("market", "slow", "vendor", "Afternoon prices are lower. Take a look.", "下午便宜了，来看看。", 1, [1]),
    ("market", "slow", "liu", "Afternoon is for cleaning up. Tomorrow's stock is coming.", "下午收摊，明天的货快到了。", 1, [1]),
    # 公交总站 [0, 1, 2]
    ("bus_station", "regular", "laoma", "First bus leaves at six. You're early.", "头班车六点发，你来早了。", 1, [0]),
    ("bus_station", "busy", "narrator", "The morning platform fills with commuters.", "早上站台挤满了赶车的人。", 1, [0]),
    ("bus_station", "slow", "laoma", "Afternoon is the slow stretch. Sit anywhere.", "下午是最闲的时候，随便坐。", 1, [1]),
    ("bus_station", "busy", "staff", "The afternoon bus is running ten minutes late.", "下午的车晚点十分钟。", 1, [1]),
    ("bus_station", "slow", "narrator", "The last bus waits under the station lights.", "末班车停在车站的灯下。", 1, [2]),
    ("bus_station", "slow", "narrator", "The evening bus map is lit by the ticket window.", "傍晚的线路图被售票窗口的灯照亮。", 1, [2]),
    # 社区中心 [0, 1]
    ("community", "slow", "narrator", "Morning class starts soon. A few chairs are still empty.", "上午的课快开始了，还有几把空椅子。", 1, [0]),
    ("community", "slow", "narrator", "Morning light fills the community room.", "晨光铺满社区活动室。", 1, [0]),
    ("community", "regular", "xiaoxu", "Afternoon practice is easier. Fewer people, more talking.", "下午练习轻松点，人少也能多聊。", 1, [1]),
    ("community", "slow", "narrator", "The afternoon class is practicing introductions.", "下午的课在练自我介绍。", 1, [1]),
]

def build_dialogue_packs():
    packs = []
    entries = []
    for i, tup in enumerate(PACKS_RAW, 1):
        venue, tag, speaker, en, zh, min_day = tup[:6]
        periods = EXISTING_PACK_PERIODS.get(i, LOCATION_PERIODS[venue])
        periods = [p for p in periods if p in LOCATION_PERIODS[venue]]
        entries.append((venue, tag, speaker, en, zh, min_day, periods))
    for (venue, tag, speaker, en, zh, min_day, periods) in NEW_PACKS:
        assert all(p in LOCATION_PERIODS[venue] for p in periods), (venue, periods)
        entries.append((venue, tag, speaker, en, zh, min_day, periods))
    for i, (venue, tag, speaker, en, zh, min_day, periods) in enumerate(entries, 1):
        info = speaker_info(speaker)
        aff_char = {"cafe": "fang", "convenience": "wang", "restaurant": "chenyi", "bar": "qiangge",
                    "home": "zhou", "park": "lin", "library": "xiaotang", "hospital": "he",
                    "cinema": "xiaozhou", "market": "liu", "bus_station": "laoma", "community": "xiaoxu"}[venue]
        req_present = [speaker] if speaker in [c["id"] for c in CHARACTERS] else []
        packs.append({
            "id": f"pack_{i:03d}", "venue": venue, "tag": tag,
            "speaker": speaker, "speaker_name": info["speaker_name"], "speaker_name_en": info["speaker_name_en"],
            "speaker_color": info["speaker_color"],
            "en": en, "zh": zh, "min_day": min_day,
            "requires_present": req_present,
            "periods": periods,
            "affinity_char": aff_char,
        })
    return packs

# ---------------------------------------------------------------- build & write

# 玩家视角的人物记录：每次与人物接触（完成一次有该人物在场的场景）逐条解锁一条。
PLAYER_NOTES = {
    "lin": [
        ("said", "“算了，反正也涨不了几块钱。”——她总把认真的话题笑着岔开。", "\"Forget it, it won't raise my pay anyway.\" She jokes away anything serious."),
        ("impression", "她记得你爱喝什么，也会把最忙的时段让给你练手。", "She remembers your usual and quietly gives you the busy hours to practice."),
        ("said", "“我刚来这座城市的时候，也以为待两年就走。”", "\"When I first came here, I thought I'd leave after two years too.\""),
        ("impression", "她把离开的车票折在口袋里，却还没决定要不要走。", "She keeps a ticket out folded in her pocket, still not sure whether to leave."),
    ],
    "fang": [
        ("said", "“客人骂你，你也要笑。这不是委屈，这是本事。”", "\"Smile even when a customer yells. That's not humiliation; it's skill.\""),
        ("impression", "她夸人只说“还行”，但会把重要的班交给你。", "Her praise is only 'not bad', yet she gives you the shifts that matter."),
        ("said", "“这家店我撑了九年，我累了。”", "\"I've held this shop for nine years. I'm tired.\""),
        ("impression", "她把账本推给你的时候，第一次用了“我们”。", "When she pushed the ledger to you, she said 'we' for the first time."),
    ],
    "zhou": [
        ("said", "“押一付三，不讲价。橘子拿着，别客气。”", "\"Three months' deposit, no bargaining. Take the oranges, don't be polite.\""),
        ("impression", "他嘴上按合同办事，心软的时候只说“这个月算了”。", "He talks like the contract, but softens with 'forget it this month'."),
        ("said", "“我儿子在国外，说明年回来看我。”", "\"My son abroad says he'll visit next year.\""),
        ("impression", "他记得楼里每一声脚步，也会问你吃饭没有。", "He knows every footstep in the building, and asks whether you've eaten."),
    ],
    "alan": [
        ("said", "“英文像一层壳，躲在里面唱，就不算我唱的。”", "\"English is a shell. Hiding inside it, it doesn't count as me singing.\""),
        ("impression", "她唱完总会先看你一眼，像在确认你有没有在听。", "After a song she looks at you first, checking whether you were listening."),
        ("said", "“我写了一首中文歌，从没唱过。”", "\"I wrote a song in Chinese. I've never sung it.\""),
        ("impression", "她把歌词纸折好收进琴箱，等一个准备好的晚上。", "She folds the lyric sheet into her guitar case, waiting for the right night."),
    ],
    "chen": [
        ("said", "“你的句子没错，只是不像活人说的。”", "\"Your sentences are right, just not how a living person speaks.\""),
        ("impression", "他每天九点来，坐窗边，写完一页才肯合上本子。", "He comes at nine, sits by the window, and only closes his notebook after a page."),
        ("said", "“我写完了一章，还没人读过。”", "\"I finished a chapter. Nobody has read it.\""),
        ("impression", "他把稿子交给你之前，反复摩挲了纸角。", "Before handing you his draft, he rubbed its corners again and again."),
    ],
    "wang": [
        ("said", "“我不看你英语几级，我看你能站几个小时。”", "\"I don't care about your English level; I care how many hours you can stand.\""),
        ("impression", "她说话快、走路快，吃饭只要五分钟。", "She talks fast, walks fast, and eats in five minutes."),
        ("said", "“我闺女明天下午开家长会。”", "\"My daughter has a parent meeting tomorrow afternoon.\""),
        ("impression", "她第一次把店交给你的时候，说了句“有事就打给我”。", "The first time she left the store to you, she said, 'Call me if anything happens.'"),
    ],
    "xiaotang": [
        ("said", "“不好意思，这个位置有人吗？”", "\"Excuse me, is this seat taken?\""),
        ("impression", "她紧张时会重复你的问题，但背起单词来很认真。", "She repeats your questions when nervous, but studies her words seriously."),
        ("said", "“我上次考了 4.5，我不知道自己还行不行。”", "\"I got a 4.5 last time. I don't know if I can still do this.\""),
        ("impression", "她开始主动给你留座位，也不再一直道歉。", "She started saving you a seat, and stopped apologizing all the time."),
    ],
    "leo": [
        ("said", "“念错没关系，敢念就行。”", "\"Mispronouncing is fine. Just dare to say it.\""),
        ("impression", "他调酒时话多，擦杯子时话少，中英文混着说。", "He talks a lot while mixing, less while wiping, mixing Chinese and English."),
        ("said", "“隔壁铺子要转租，我钱不够。”", "\"The shop next door is for rent. I don't have enough.\""),
        ("impression", "他把两只杯子并排放好，等你说一个计划。", "He lines up two glasses and waits for you to make a plan."),
    ],
    "liu": [
        ("said", "“小钱也是钱，日子就是这么一分一分过的。”", "\"Small money is still money. That's how days are lived, cent by cent.\""),
        ("impression", "她嘴上不饶人，秤却从来没缺过。", "She's sharp-tongued, but her scale is never short."),
        ("said", "“今天来得早，好西红柿在左边。”", "\"You're early today. The good tomatoes are on the left.\""),
        ("impression", "她开始给你留最好的菜，也只多收你该付的钱。", "She started saving the best vegetables for you, and charging only what's fair."),
    ],
    "laozheng": [
        ("said", "“我在这儿坐了六年，你算老几？”", "\"I've sat here six years. Who are you?\""),
        ("impression", "他不是坏人，只是把“先来后到”看得比什么都重。", "He's not cruel, just values first-come-first-served above everything."),
        ("said", "“这位置我坐了六年。”", "\"I've sat in this seat for six years.\""),
        ("impression", "他不再赶你走，偶尔还会替你说一句“她懂规矩”。", "He stopped chasing you off, and sometimes says, 'She knows the rules.'"),
    ],
    "xiaomei": [
        ("said", "“你能不能小点声？我明天早班。”", "\"Could you keep it down? I have an early shift tomorrow.\""),
        ("impression", "她睡眠浅，说话不客气，但也不是无理取闹。", "She sleeps lightly and speaks bluntly, but she isn't unreasonable."),
        ("said", "“昨晚对不起，我那天心情很差。”", "\"Sorry about last night. I was having a bad day.\""),
        ("impression", "她会在走廊里冲你点点头，算是打过招呼。", "She nods at you in the hallway now, which counts as hello."),
    ],
    "qiangge": [
        ("said", "“新来的，周五晚上顶得住吗？”", "\"New guy, can you handle a Friday night?\""),
        ("impression", "他说话像行规，算账像催债，只信“顶得住”的人。", "He speaks in house rules and collects like a debt collector; he trusts people who hold up."),
        ("said", "“我招谁惹谁了？”", "\"Who did I wrong?\""),
        ("impression", "他开始把新人交给你带，自己退到吧台后面看着。", "He started handing rookies to you and watching from behind the bar."),
    ],
    "xiaoxu": [
        ("said", "“说错了也没关系，这里没人收你的钱。”", "\"It's okay to say it wrong. Nobody charges you here.\""),
        ("impression", "她说话温和，做事利落，总记得谁练到哪一句。", "She speaks gently and works briskly, remembering where each person left off."),
        ("said", "“你回来了！今天我们练自我介绍。”", "\"You came back! Today we're practicing introductions.\""),
        ("impression", "她把你留下来帮忙摆椅子，说“熟人多了，课堂才像课堂”。", "She asked you to stay and set chairs: 'A class feels like a class when there are familiar faces.'"),
    ],
    "laoma": [
        ("said", "“上车坐稳。这座城市晚上风大。”", "\"Sit tight. The wind is strong in this city at night.\""),
        ("impression", "他话少，却记得每一站的名字，也会等你跑上车。", "He speaks little, but knows every stop and waits when he sees you running."),
        ("said", "“明天还是这个点？坐前面，我叫你。”", "\"Same time tomorrow? Sit up front, I'll wake you.\""),
        ("impression", "他开始把靠前的座位留给你，偶尔说一句天气。", "He started saving you the front seat, and sometimes mentions the weather."),
    ],
    "xiaozhou": [
        ("said", "“一个人看电影，也没什么不好。”", "\"Watching a film alone isn't so bad.\""),
        ("impression", "她记得常客坐哪一排，也会把好位置留出来。", "She remembers which row the regulars prefer, and saves the good seats."),
        ("said", "“六排中间，我给你留着。”", "\"Row six, middle. I saved it for you.\""),
        ("impression", "她第一次一个人看完了一场电影，回头跟你说了这件事。", "She watched a film alone for the first time, and told you about it."),
    ],
    "he": [
        ("said", "“休息不是偷懒，是工作的一部分。”", "\"Rest isn't laziness. It's part of the work.\""),
        ("impression", "她说话简练、动作快，却记得每个复查病人的名字。", "She's brisk and brief, yet remembers every returning patient's name."),
        ("said", "“结果正常，但你需要多睡觉。”", "\"Your results are normal, but you need more sleep.\""),
        ("impression", "她开始在复诊单背面写一句“别熬夜”，像多管闲事的提醒。", "She started writing 'don't stay up late' on your slip, like a busybody's reminder."),
    ],
    "chenyi": [
        ("said", "“菜可以慢一点，话不能少一句。”", "\"The food can be slow, but you can't skip a word.\""),
        ("impression", "她嗓门大，心不坏，忙起来连自己吃饭都忘。", "She's loud and decent-hearted, and forgets her own meals when it's busy."),
        ("said", "“你手脚快了，别飘。”", "\"You're getting faster. Don't let it go to your head.\""),
        ("impression", "她开始让你替她看午市，自己去后厨吃两口饭。", "She started letting you watch the lunch rush while she grabs a few bites in back."),
    ],
}

def fix_data():
    # 修正结尾文案中的中英混排
    for e in ENDINGS:
        if e["id"] == "share_kept":
            e["lines"][1] = "方姐把百分之二十的分红推到你面前：拿着，下个月还要一起扛。"
    # 方姐下午在场条件调整为好感 >=20（初始 25，第一天下午可遇见）
    char_ids = {c["id"] for c in CHARACTERS}
    for c in CHARACTERS:
        if c["id"] == "fang":
            c["schedule"][1]["condition"] = {"affinity": {"fang": 20}}
            c["condition_note"] = "工作日下午好感 ≥20 才会在店里。"
        notes = PLAYER_NOTES[c["id"]]
        c["player_notes"] = [{"kind": k, "zh": zh, "en": en} for (k, zh, en) in notes]
    # 好感只绑定到具体场景中真正接触到的人物；重复排班不再加好感
    for card in CARDS:
        contact = set(card.get("requires_present", [])) | {
            b.get("speaker") for b in card.get("beats", []) if b.get("speaker") in char_ids
        }
        if card.get("repeatable"):
            card["reward"]["affinity"] = {}
        else:
            card["reward"]["affinity"] = {
                k: v for k, v in card["reward"]["affinity"].items() if k in contact
            }

fix_data()
PACKS = build_dialogue_packs()

dump("config.json", CONFIG)
dump("locations.json", LOCATIONS)
dump("characters.json", CHARACTERS)
dump("upgrades.json", UPGRADES)
dump("endings.json", ENDINGS)
dump("phrases.json", {
    "pools": {v: [{"id": p[0], "en": p[1], "zh": p[2]} for p in arr] for v, arr in POOLS.items()},
    "distractors": DISTRACTORS,
})
dump("cards.json", CARDS)
dump("dialogue_packs.json", PACKS)

# quick summary
from collections import Counter
print("cards by venue:", dict(Counter(c["venue"] for c in CARDS)))
print("cards by kind:", dict(Counter(c["kind"] for c in CARDS)))
print("packs by venue:", dict(Counter(p["venue"] for p in PACKS)))
print("packs by tag:", dict(Counter(p["tag"] for p in PACKS)))
print("upgrades by state:", dict(Counter(u["state"] for u in UPGRADES)))
assert len(CARDS) == 54, len(CARDS)
assert len(PACKS) == len(PACKS_RAW) + len(NEW_PACKS), len(PACKS)
assert len(UPGRADES) == 15, len(UPGRADES)
assert len(ENDINGS) == 20, len(ENDINGS)
assert len(CHARACTERS) == 17, len(CHARACTERS)
assert len(LOCATIONS) == 13, len(LOCATIONS)
