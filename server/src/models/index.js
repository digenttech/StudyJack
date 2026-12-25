import crypto from 'node:crypto';
import mongoose from 'mongoose';

const { Schema } = mongoose;
const Mixed = Schema.Types.Mixed;

export const newId = () => crypto.randomBytes(12).toString('hex');

const makeSchema = (fields, options = {}) => {
  const schema = new Schema(
    {
      _id: { type: String, default: newId },
      ...fields,
    },
    {
      versionKey: false,
      timestamps: options.timestamps !== false,
      minimize: false,
      toJSON: { virtuals: true },
      toObject: { virtuals: true },
      ...(options.collection ? { collection: options.collection } : {}),
    }
  );
  schema.virtual('id').get(function getVirtualId() {
    return this._id;
  });
  return schema;
};

const modelOrReuse = (name, schema) => mongoose.models[name] || mongoose.model(name, schema);

/* ---------------- 1. Centre ---------------- */
const centreSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    branchCode: { type: String, required: true },
    ownerName: { type: String, default: '' },
    address: { type: String, default: '' },
    contact: { type: String, default: '' },
    email: { type: String, default: '' },
    isActive: { type: Boolean, default: true },
  },
  { collection: 'centres' }
);

/* ---------------- 2. FinancialYear ---------------- */
const financialYearSchema = makeSchema(
  {
    finYear: { type: String, required: true, unique: true },
    isCurrent: { type: Boolean, default: false, index: true },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'financial_years' }
);

/* ---------------- 3. User ---------------- */
const userSchema = makeSchema(
  {
    name: { type: String, required: true },
    loginName: { type: String, required: true, unique: true },
    email: { type: String, default: '' },
    password: { type: String, required: true },
    roleType: {
      type: String,
      enum: ['Student', 'Faculty', 'Counselor', 'BranchHead', 'Admin'],
      default: 'Admin',
      index: true,
    },
    centreId: { type: String, default: null, index: true },
    enquiryId: { type: String, default: null, index: true },
    studentId: { type: String, default: null, index: true },
    mobile: { type: String, default: '' },
    otherContact: { type: String, default: '' },
    photoUrl: { type: String, default: '' },
    backColor: { type: String, default: '#177bbb' },
    isActive: { type: Boolean, default: true, index: true },
    resetToken: { type: String, default: null },
    resetTokenExpiry: { type: Date, default: null },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'users' }
);

/* ---------------- 4. MenuItem ---------------- */
const menuItemSchema = makeSchema(
  {
    key: { type: String, required: true, unique: true },
    menuName: { type: String, required: true },
    menuPath: { type: String, required: true },
    section: { type: String, default: 'Overview' },
    parentMenu: { type: String, default: '' },
    seqNo: { type: Number, default: 1, index: true },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'menu_items' }
);

/* ---------------- 5. RolePermission ---------------- */
const rolePermissionSchema = makeSchema(
  {
    roleType: {
      type: String,
      enum: ['Student', 'Faculty', 'Counselor', 'BranchHead', 'Admin'],
      required: true,
      unique: true,
    },
    allowedKeys: { type: [String], default: [] },
  },
  { collection: 'role_permissions' }
);

/* ---------------- 6. MessageTemplate ---------------- */
const messageTemplateSchema = makeSchema(
  {
    code: { type: String, required: true, unique: true },
    title: { type: String, required: true },
    channel: { type: String, enum: ['SMS', 'Email', 'Notice'], default: 'SMS' },
    subject: { type: String, default: '' },
    body: { type: String, required: true },
    isActive: { type: Boolean, default: true },
  },
  { collection: 'message_templates' }
);

/* ---------------- 7. OfferType ---------------- */
const offerTypeSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'offer_types' }
);

/* ---------------- 8. Topic ---------------- */
const topicSchema = makeSchema(
  {
    name: { type: String, required: true, index: true },
    shortDescription: { type: String, default: '' },
    learningObjectives: { type: String, default: '' },
    studyMaterials: { type: Mixed, default: [] },
    recordedLectureUrl: { type: String, default: '' },
    recordedLectureTitle: { type: String, default: '' },
    additionalResources: { type: Mixed, default: [] },
    sortOrder: { type: Number, default: 1 },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    syllabusIds: { type: [String], default: [] },
    moduleIds: { type: [String], default: [] },
  },
  { collection: 'topics' }
);

/* ---------------- 9. Syllabus ---------------- */
const syllabusSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    topicIds: { type: [String], default: [] },
    moduleIds: { type: [String], default: [] },
  },
  { collection: 'syllabi' }
);

/* ---------------- 10. Module ---------------- */
const moduleSchema = makeSchema(
  {
    name: { type: String, required: true, index: true },
    code: { type: String, default: '' },
    moduleNumber: { type: Number, default: 1, index: true },
    sortOrder: { type: Number, default: 1 },
    description: { type: String, default: '' },
    topicOrder: { type: [String], default: [] },
    facultyId: { type: String, default: null, index: true },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    syllabusIds: { type: [String], default: [] },
    topicIds: { type: [String], default: [] },
    courseIds: { type: [String], default: [] },
  },
  { collection: 'modules' }
);

/* ---------------- 11. Course ---------------- */
const courseSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    fullName: { type: String, default: '' },
    shortName: { type: String, default: '' },
    category: { type: String, default: 'General', index: true },
    thumbnailUrl: { type: String, default: '' },
    description: { type: String, default: '' },
    objectives: { type: String, default: '' },
    whatYouWillLearn: { type: Mixed, default: [] },
    outcomes: { type: Mixed, default: [] },
    moduleOrder: { type: [String], default: [] },
    moduleTeachers: { type: Mixed, default: {} },
    leadFacultyId: { type: String, default: null, index: true },
    noOfSemester: { type: Number, default: 1 },
    duration: { type: String, default: '3 Months' },
    fee: { type: Number, default: 0 },
    discount: { type: Number, default: 0 },
    discountPercent: { type: Number, default: 0 },
    actualFee: { type: Number, default: 0 },
    admissionFee: { type: Number, default: 0 },
    examFee: { type: Number, default: 0 },
    registrationFee: { type: Number, default: 0 },
    noOfInstallment: { type: Number, default: 1 },
    offerTypeId: { type: String, default: null, index: true },
    eligibility: { type: String, default: '' },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    moduleIds: { type: [String], default: [] },
  },
  { collection: 'courses' }
);

/* ---------------- 12. Application ---------------- */
const applicationSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null, index: true },
    modifiedById: { type: String, default: null },
    mappingIds: { type: [String], default: [] },
  },
  { collection: 'applications' }
);

/* ---------------- 13. ApplicationMapping ---------------- */
const applicationMappingSchema = makeSchema(
  {
    courseId: { type: String, required: true, index: true },
    semester: { type: Number, required: true },
    applicationIds: { type: [String], default: [] },
    createdById: { type: String, default: null },
  },
  { collection: 'application_mappings' }
);
applicationMappingSchema.index({ courseId: 1, semester: 1 }, { unique: true });

/* ---------------- 14. Enquiry ---------------- */
const enquirySchema = makeSchema(
  {
    enquiryNo: { type: String, required: true, unique: true },
    enquiryDate: { type: Date, default: Date.now, index: true },
    session: { type: String, default: '2025-2026' },
    name: { type: String, required: true },
    dob: { type: Date, default: null },
    fatherName: { type: String, required: true },
    occupation: { type: String, default: 'Student' },
    otherOccupation: { type: String, default: '' },
    qualification: { type: String, default: '12th' },
    otherQualification: { type: String, default: '' },
    address: { type: String, required: true },
    mobile: { type: String, required: true, index: true },
    phone: { type: String, default: '' },
    email: { type: String, default: '' },
    courseIds: { type: [String], default: [] },
    referenceBy: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    batchMode: { type: String, enum: ['Online', 'Offline'], default: 'Offline', index: true },
    convertedToStudent: { type: Boolean, default: false, index: true },
    isDead: { type: Boolean, default: false, index: true },
    isActive: { type: Boolean, default: true, index: true },
    dueDate: { type: Date, default: null },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'enquiries' }
);
enquirySchema.index({ isActive: 1, convertedToStudent: 1, isDead: 1, enquiryDate: -1 });
enquirySchema.index({ isActive: 1, convertedToStudent: 1, createdAt: -1 });

/* ---------------- 15. EnquiryFollowUp ---------------- */
const enquiryFollowUpSchema = makeSchema(
  {
    enquiryId: { type: String, required: true, index: true },
    remark: { type: String, required: true },
    dueDate: { type: Date, default: null },
    isDead: { type: Boolean, default: false },
    createdByName: { type: String, default: 'Admin' },
    createdAt: { type: Date, default: Date.now },
  },
  { collection: 'enquiry_follow_ups', timestamps: false }
);
enquiryFollowUpSchema.index({ enquiryId: 1, createdAt: -1 });

/* ---------------- 16. OnlineEnquiry ---------------- */
const onlineEnquirySchema = makeSchema(
  {
    name: { type: String, required: true },
    phone: { type: String, required: true },
    email: { type: String, default: '' },
    course: { type: String, default: '' },
    location: { type: String, default: '' },
    batchMode: { type: String, enum: ['Online', 'Offline'], default: 'Online' },
    remark: { type: String, default: '' },
    convertedToEnquiry: { type: Boolean, default: false, index: true },
  },
  { collection: 'online_enquiries' }
);

/* ---------------- 17. SeminarForm ---------------- */
const seminarFormSchema = makeSchema(
  {
    title: { type: String, required: true },
    slug: { type: String, required: true, unique: true },
    description: { type: String, default: '' },
    seminarDate: { type: String, default: '' },
    seminarTime: { type: String, default: '' },
    venue: { type: String, default: '' },
    speaker: { type: String, default: '' },
    accentColor: { type: String, default: '#079EDF' },
    centreId: { type: String, default: null, index: true },
    defaultCourseId: { type: String, default: null },
    isActive: { type: Boolean, default: true, index: true },
    preventDuplicatePhone: { type: Boolean, default: true },
    autoConvertToEnquiry: { type: Boolean, default: false },
    successMessage: {
      type: String,
      default: 'Thank you for registering! Your seat is confirmed and our team will contact you soon.',
    },
    fields: { type: Mixed, default: [] },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'seminar_forms' }
);

/* ---------------- 18. SeminarResponse ---------------- */
const seminarResponseSchema = makeSchema(
  {
    seminarFormId: { type: String, required: true, index: true },
    name: { type: String, default: '' },
    phone: { type: String, default: '', index: true },
    email: { type: String, default: '' },
    courseInterest: { type: String, default: '' },
    location: { type: String, default: '' },
    answers: { type: Mixed, default: {} },
    convertedToEnquiry: { type: Boolean, default: false, index: true },
    enquiryId: { type: String, default: null },
    submittedAt: { type: Date, default: Date.now },
  },
  { collection: 'seminar_responses' }
);

/* ---------------- 19. Student ---------------- */
const studentSchema = makeSchema(
  {
    studentCode: { type: String, required: true, unique: true },
    formNo: { type: Number, default: null },
    issueDate: { type: Date, default: Date.now },
    admissionDate: { type: Date, default: null, index: true },
    session: { type: String, default: '2025-2026' },
    enquiryId: { type: String, default: null, index: true },
    name: { type: String, required: true },
    dob: { type: Date, default: null },
    gender: { type: String, default: 'Male' },
    fatherName: { type: String, default: '' },
    motherName: { type: String, default: '' },
    occupation: { type: String, default: 'Student' },
    monthlyIncome: { type: String, default: '' },
    qualification: { type: String, default: '12th' },
    passingYear: { type: String, default: '' },
    category: { type: String, default: 'General' },
    addressLine1: { type: String, default: '' },
    addressLine2: { type: String, default: '' },
    city: { type: String, default: '' },
    district: { type: String, default: '' },
    state: { type: String, default: 'Uttar Pradesh' },
    pinCode: { type: String, default: '' },
    phone: { type: String, default: '' },
    mobile: { type: String, required: true, index: true },
    otherContact: { type: String, default: '' },
    email: { type: String, default: '' },
    photoUrl: { type: String, default: '' },
    examCentre: { type: String, default: '' },
    examMonth: { type: String, default: '' },
    cccRegNo: { type: String, default: '' },
    oLevelRegNo: { type: String, default: '' },
    oLevelPassword: { type: String, default: '' },
    nielitEmail: { type: String, default: '' },
    nielitEmailPassword: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    batchMode: { type: String, enum: ['Online', 'Offline'], default: 'Offline', index: true },
    isDropped: { type: Boolean, default: false, index: true },
    studentStatus: {
      type: String,
      enum: ['Running', 'Completed', 'Transfered', 'Dropped'],
      default: 'Running',
      index: true,
    },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'students' }
);
studentSchema.index({ isActive: 1, isDropped: 1, admissionDate: -1, createdAt: -1 });
studentSchema.index({ isActive: 1, isDropped: 1, batchMode: 1 });

/* ---------------- 20. StudentCourseFee ---------------- */
const studentCourseFeeSchema = makeSchema(
  {
    studentId: { type: String, required: true, index: true },
    courseId: { type: String, required: true, index: true },
    courseFee: { type: Number, default: 0 },
    discount: { type: Number, default: 0 },
    actualFee: { type: Number, default: 0 },
    downPayment: { type: Number, default: 0 },
    downPaymentPaid: { type: Number, default: 0 },
    noOfInst: { type: Number, default: 1 },
    installmentAmt: { type: Number, default: 0 },
    installmentsPaidCount: { type: Number, default: 0 },
    totalAmountPaid: { type: Number, default: 0 },
    outstandingAmt: { type: Number, default: 0, index: true },
    examFee: { type: Number, default: 0 },
    examFeePaid: { type: Number, default: 0 },
    registrationFee: { type: Number, default: 0 },
    registrationFeePaid: { type: Number, default: 0 },
    isFeeScheduled: { type: Boolean, default: true },
    instStartDate: { type: Date, default: null },
    instEndDate: { type: Date, default: null },
  },
  { collection: 'student_course_fees', timestamps: false }
);
studentCourseFeeSchema.index({ studentId: 1, courseId: 1 });
studentCourseFeeSchema.index({ courseId: 1, outstandingAmt: 1 });

/* ---------------- 21. FormAllocation ---------------- */
const formAllocationSchema = makeSchema(
  {
    centreId: { type: String, required: true, index: true },
    issueDate: { type: Date, default: Date.now },
    formFrom: { type: Number, required: true },
    formTo: { type: Number, required: true },
    session: { type: String, default: '2025-2026' },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'form_allocations' }
);

/* ---------------- 22. BatchDay ---------------- */
const batchDaySchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    seqNo: { type: Number, default: 1, index: true },
    centreId: { type: String, default: null, index: true },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'batch_days' }
);

/* ---------------- 23. ClassRoom ---------------- */
const classRoomSchema = makeSchema(
  {
    name: { type: String, required: true, unique: true },
    seqNo: { type: Number, default: 1, index: true },
    centreId: { type: String, default: null, index: true },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'class_rooms' }
);

/* ---------------- 24. TimeSchedule ---------------- */
const timeScheduleSchema = makeSchema(
  {
    label: { type: String, required: true },
    startTime: { type: String, required: true },
    endTime: { type: String, required: true },
    seqNo: { type: Number, default: 1, index: true },
    centreId: { type: String, default: null, index: true },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'time_schedules' }
);

/* ---------------- 25. Batch ---------------- */
const batchSchema = makeSchema(
  {
    name: { type: String, required: true },
    batchDaysId: { type: String, required: true, index: true },
    timeScheduleId: { type: String, required: true, index: true },
    classRoomId: { type: String, required: true, index: true },
    facultyId: { type: String, default: null, index: true },
    courseIds: { type: [String], default: [] },
    batchMode: { type: String, enum: ['Online', 'Offline'], default: 'Offline', index: true },
    status: {
      type: String,
      enum: ['Running', 'Postponed', 'Completed', 'Transfered'],
      default: 'Running',
      index: true,
    },
    startDate: { type: Date, default: Date.now },
    endDate: { type: Date, required: true },
    currentModule: { type: String, default: 'M1: IT Tools' },
    currentSyllabus: { type: String, default: 'Fundamentals & Office' },
    currentTopic: { type: String, default: 'Computer Basics' },
    centreId: { type: String, default: null, index: true },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null },
    modifiedById: { type: String, default: null },
  },
  { collection: 'batches' }
);
batchSchema.index({ isActive: 1, status: 1, createdAt: -1 });

/* ---------------- 26. BatchStudent ---------------- */
const batchStudentSchema = makeSchema(
  {
    batchId: { type: String, required: true, index: true },
    studentId: { type: String, required: true, index: true },
    courseId: { type: String, default: null, index: true },
    status: {
      type: String,
      enum: ['Running', 'Postponed', 'Completed', 'Transfered'],
      default: 'Running',
    },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true, index: true },
    createdAt: { type: Date, default: Date.now },
  },
  { collection: 'batch_students', timestamps: false }
);
batchStudentSchema.index({ batchId: 1, isActive: 1 });
batchStudentSchema.index({ studentId: 1, isActive: 1 });

/* ---------------- 27. BatchSyllabusProgress ---------------- */
const batchSyllabusProgressSchema = makeSchema(
  {
    batchId: { type: String, required: true, index: true },
    moduleName: { type: String, default: '' },
    syllabusName: { type: String, default: '' },
    topicName: { type: String, required: true },
    status: { type: String, enum: ['Pending', 'Completed'], default: 'Completed' },
    remark: { type: String, default: '' },
    date: { type: Date, default: Date.now },
  },
  { collection: 'batch_syllabus_progress', timestamps: false }
);

/* ---------------- 28. Attendance ---------------- */
const attendanceSchema = makeSchema(
  {
    batchId: { type: String, required: true, index: true },
    dateKey: { type: String, required: true, index: true },
    date: { type: Date, required: true },
    centreId: { type: String, default: null, index: true },
    markedById: { type: String, default: null },
  },
  { collection: 'attendances' }
);
attendanceSchema.index({ batchId: 1, dateKey: 1 }, { unique: true });

/* ---------------- 29. AttendanceEntry ---------------- */
const attendanceEntrySchema = makeSchema(
  {
    attendanceId: { type: String, required: true, index: true },
    studentId: { type: String, required: true, index: true },
    status: {
      type: String,
      enum: ['Present', 'Absent', 'Lab', 'NotClass', 'Leave', 'Holiday'],
      default: 'Present',
    },
    remark: { type: String, default: '' },
  },
  { collection: 'attendance_entries', timestamps: false }
);
attendanceEntrySchema.index({ attendanceId: 1, studentId: 1 });

/* ---------------- 30. FeePayment ---------------- */
const feePaymentSchema = makeSchema(
  {
    receiptNo: { type: String, required: true, unique: true },
    studentId: { type: String, required: true, index: true },
    studentCode: { type: String, required: true, index: true },
    studentName: { type: String, required: true },
    mobile: { type: String, default: '' },
    courseId: { type: String, required: true, index: true },
    courseName: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    feeType: {
      type: String,
      enum: ['DownPayment', 'InstallmentAmount', 'ExamFee', 'Registration', 'Settlement'],
      required: true,
    },
    amountPaid: { type: Number, required: true },
    cautionFee: { type: Number, default: 0 },
    bookFee: { type: Number, default: 0 },
    serviceTaxRate: { type: Number, default: 0 },
    cess1Rate: { type: Number, default: 0 },
    cess2Rate: { type: Number, default: 0 },
    taxAmount: { type: Number, default: 0 },
    couponCode: { type: String, default: '' },
    couponDiscount: { type: Number, default: 0 },
    totalAmount: { type: Number, default: 0 },
    outstandingAfter: { type: Number, default: 0 },
    receivedDate: { type: Date, default: Date.now, index: true },
    session: { type: String, default: '2025-2026', index: true },
    semester: { type: Number, default: null },
    moduleName: { type: String, default: '' },
    moduleNo: { type: Number, default: null },
    examMonth: { type: String, default: '' },
    examYear: { type: Number, default: null },
    examCentre: { type: String, default: '' },
    remark: { type: String, default: '' },
    paymentMode: { type: String, default: 'Cash' },
    transactionId: { type: String, default: '', index: true },
    razorpayOrderId: { type: String, default: '', index: true },
    razorpayPaymentId: { type: String, default: '' },
    razorpaySignature: { type: String, default: '' },
    gatewayMethod: { type: String, default: '' },
    paymentStatus: { type: String, default: 'Paid' },
    gatewayFee: { type: Number, default: 0 },
    gatewayTax: { type: Number, default: 0 },
    settledAmount: { type: Number, default: 0 },
    settlementId: { type: String, default: '' },
    settlementUtr: { type: String, default: '' },
    settlementStatus: { type: String, default: 'Settled' },
    settledAt: { type: Date, default: null },
    createdById: { type: String, default: null },
    createdByName: { type: String, default: '' },
  },
  { collection: 'fee_payments' }
);
feePaymentSchema.index({ studentId: 1, receivedDate: -1 });
feePaymentSchema.index({ session: 1, receivedDate: -1 });

/* ---------------- 31. PaymentTransaction ---------------- */
const paymentTransactionSchema = makeSchema(
  {
    txnRef: { type: String, required: true, unique: true },
    purpose: { type: String, default: 'FeePayment' },
    studentId: { type: String, default: null, index: true },
    enquiryId: { type: String, default: null, index: true },
    studentCode: { type: String, required: true, index: true },
    studentName: { type: String, required: true },
    mobile: { type: String, default: '' },
    courseId: { type: String, required: true, index: true },
    courseName: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    feeType: {
      type: String,
      enum: ['DownPayment', 'InstallmentAmount', 'ExamFee', 'Registration', 'Settlement'],
      default: 'InstallmentAmount',
    },
    feePaymentId: { type: String, default: null, index: true },
    receiptNo: { type: String, default: '' },
    amount: { type: Number, required: true },
    cautionFee: { type: Number, default: 0 },
    bookFee: { type: Number, default: 0 },
    taxAmount: { type: Number, default: 0 },
    couponCode: { type: String, default: '' },
    couponDiscount: { type: Number, default: 0 },
    totalAmount: { type: Number, default: 0 },
    currency: { type: String, default: 'INR' },
    paymentMode: { type: String, default: 'Razorpay' },
    gatewayMethod: { type: String, default: '' },
    transactionId: { type: String, default: '', index: true },
    razorpayOrderId: { type: String, default: '', index: true },
    razorpayPaymentId: { type: String, default: '' },
    status: { type: String, default: 'Created', index: true },
    failureReason: { type: String, default: '' },
    gatewayFee: { type: Number, default: 0 },
    gatewayTax: { type: Number, default: 0 },
    settledAmount: { type: Number, default: 0 },
    settlementId: { type: String, default: '' },
    settlementUtr: { type: String, default: '' },
    settlementStatus: { type: String, default: 'Pending', index: true },
    settledAt: { type: Date, default: null },
    notes: { type: Mixed, default: null },
    paidAt: { type: Date, default: null },
    createdById: { type: String, default: null },
    createdByName: { type: String, default: '' },
  },
  { collection: 'payment_transactions' }
);

/* ---------------- 32. Coupon ---------------- */
const couponSchema = makeSchema(
  {
    code: { type: String, required: true, unique: true, index: true },
    description: { type: String, default: '' },
    discountType: { type: String, default: 'Flat' },
    discountValue: { type: Number, required: true },
    maxDiscount: { type: Number, default: 0 },
    minAmount: { type: Number, default: 0 },
    applicableScope: { type: String, default: 'All' },
    courseId: { type: String, default: null, index: true },
    usageLimit: { type: Number, default: 0 },
    usedCount: { type: Number, default: 0 },
    expiresAt: { type: Date, default: null },
    isActive: { type: Boolean, default: true, index: true },
    createdById: { type: String, default: null },
  },
  { collection: 'coupons' }
);

/* ---------------- 33. Question ---------------- */
const questionSchema = makeSchema(
  {
    text: { type: String, required: true },
    option1: { type: String, required: true },
    option2: { type: String, required: true },
    option3: { type: String, required: true },
    option4: { type: String, required: true },
    correctOption: { type: Number, required: true },
    marks: { type: Number, default: 1 },
    applicationId: { type: String, default: null, index: true },
    courseId: { type: String, default: null, index: true },
    semester: { type: Number, default: 1 },
    isActive: { type: Boolean, default: true, index: true },
  },
  { collection: 'questions' }
);

/* ---------------- 34. ExamSchedule ---------------- */
const examScheduleSchema = makeSchema(
  {
    studentId: { type: String, required: true, index: true },
    studentCode: { type: String, required: true, index: true },
    studentName: { type: String, required: true },
    mobile: { type: String, default: '' },
    courseId: { type: String, required: true, index: true },
    courseName: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    semester: { type: Number, default: 1 },
    examDate: { type: Date, required: true, index: true },
    examTime: { type: String, default: '10:00 AM' },
    password: { type: String, required: true },
    feeReceiptId: { type: String, default: null },
    isActive: { type: Boolean, default: false, index: true },
    isCompleted: { type: Boolean, default: false, index: true },
    submittedAt: { type: Date, default: null },
    marksObtained: { type: Number, default: 0 },
    totalMarks: { type: Number, default: 0 },
    percentage: { type: Number, default: 0 },
    attendance: { type: String, default: 'Scheduled' },
    createdById: { type: String, default: null },
  },
  { collection: 'exam_schedules' }
);

/* ---------------- 35. ExamAnswer ---------------- */
const examAnswerSchema = makeSchema(
  {
    examScheduleId: { type: String, required: true, index: true },
    questionId: { type: String, default: null, index: true },
    selectedOption: { type: Number, default: null },
    isCorrect: { type: Boolean, default: false },
    marks: { type: Number, default: 0 },
  },
  { collection: 'exam_answers', timestamps: false }
);

/* ---------------- 36. ExamDetail ---------------- */
const examDetailSchema = makeSchema(
  {
    studentId: { type: String, default: null, index: true },
    studentCode: { type: String, required: true, index: true },
    studentName: { type: String, default: '' },
    courseId: { type: String, default: null, index: true },
    courseName: { type: String, default: '' },
    courseCategory: { type: String, enum: ['CCC', 'O_Level', 'Other'], default: 'Other', index: true },
    centreId: { type: String, default: null },
    semester: { type: Number, default: 1 },
    module: { type: String, default: '' },
    moduleNo: { type: Number, default: null },
    examMonth: { type: String, default: '' },
    examYear: { type: Number, default: null },
    examCentre: { type: String, default: '' },
    cccRegNo: { type: String, default: '' },
    oLevelRegNo: { type: String, default: '' },
    oLevelPassword: { type: String, default: '' },
    nielitEmail: { type: String, default: '' },
    nielitEmailPassword: { type: String, default: '' },
    marksObtained: { type: Number, default: 0 },
    totalMarks: { type: Number, default: 100 },
    percentage: { type: Number, default: 0 },
    grade: { type: String, default: '' },
    examDate: { type: Date, default: null },
    feeReceiptId: { type: String, default: null },
    isDropped: { type: Boolean, default: false },
  },
  { collection: 'exam_details' }
);

/* ---------------- 37. Placement ---------------- */
const placementSchema = makeSchema(
  {
    studentId: { type: String, default: null, index: true },
    studentCode: { type: String, required: true },
    studentName: { type: String, required: true },
    mobile: { type: String, default: '' },
    email: { type: String, default: '' },
    courseId: { type: String, default: null, index: true },
    courseName: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    company: { type: String, required: true },
    post: { type: String, default: '' },
    salary: { type: Number, default: 0 },
    dateOfJoining: { type: Date, default: Date.now, index: true },
    reference: { type: String, default: '' },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true },
  },
  { collection: 'placements' }
);

/* ---------------- 38. InterviewTraining ---------------- */
const interviewTrainingSchema = makeSchema(
  {
    studentId: { type: String, default: null, index: true },
    studentCode: { type: String, required: true },
    studentName: { type: String, required: true },
    mobile: { type: String, default: '' },
    email: { type: String, default: '' },
    courseId: { type: String, default: null, index: true },
    courseName: { type: String, default: '' },
    centreId: { type: String, default: null, index: true },
    topic: { type: String, default: 'HR & Technical Mock Interview' },
    trainerName: { type: String, default: '' },
    trainingDate: { type: Date, default: Date.now, index: true },
    status: { type: String, enum: ['Scheduled', 'Completed', 'Absent'], default: 'Scheduled' },
    remark: { type: String, default: '' },
    isActive: { type: Boolean, default: true },
  },
  { collection: 'interview_trainings' }
);

export const Models = {
  centre: modelOrReuse('Centre', centreSchema),
  financialYear: modelOrReuse('FinancialYear', financialYearSchema),
  user: modelOrReuse('User', userSchema),
  menuItem: modelOrReuse('MenuItem', menuItemSchema),
  rolePermission: modelOrReuse('RolePermission', rolePermissionSchema),
  messageTemplate: modelOrReuse('MessageTemplate', messageTemplateSchema),
  offerType: modelOrReuse('OfferType', offerTypeSchema),
  topic: modelOrReuse('Topic', topicSchema),
  syllabus: modelOrReuse('Syllabus', syllabusSchema),
  module: modelOrReuse('Module', moduleSchema),
  course: modelOrReuse('Course', courseSchema),
  application: modelOrReuse('Application', applicationSchema),
  applicationMapping: modelOrReuse('ApplicationMapping', applicationMappingSchema),
  enquiry: modelOrReuse('Enquiry', enquirySchema),
  enquiryFollowUp: modelOrReuse('EnquiryFollowUp', enquiryFollowUpSchema),
  onlineEnquiry: modelOrReuse('OnlineEnquiry', onlineEnquirySchema),
  seminarForm: modelOrReuse('SeminarForm', seminarFormSchema),
  seminarResponse: modelOrReuse('SeminarResponse', seminarResponseSchema),
  student: modelOrReuse('Student', studentSchema),
  studentCourseFee: modelOrReuse('StudentCourseFee', studentCourseFeeSchema),
  formAllocation: modelOrReuse('FormAllocation', formAllocationSchema),
  batchDay: modelOrReuse('BatchDay', batchDaySchema),
  classRoom: modelOrReuse('ClassRoom', classRoomSchema),
  timeSchedule: modelOrReuse('TimeSchedule', timeScheduleSchema),
  batch: modelOrReuse('Batch', batchSchema),
  batchStudent: modelOrReuse('BatchStudent', batchStudentSchema),
  batchSyllabusProgress: modelOrReuse('BatchSyllabusProgress', batchSyllabusProgressSchema),
  attendance: modelOrReuse('Attendance', attendanceSchema),
  attendanceEntry: modelOrReuse('AttendanceEntry', attendanceEntrySchema),
  feePayment: modelOrReuse('FeePayment', feePaymentSchema),
  paymentTransaction: modelOrReuse('PaymentTransaction', paymentTransactionSchema),
  coupon: modelOrReuse('Coupon', couponSchema),
  question: modelOrReuse('Question', questionSchema),
  examSchedule: modelOrReuse('ExamSchedule', examScheduleSchema),
  examAnswer: modelOrReuse('ExamAnswer', examAnswerSchema),
  examDetail: modelOrReuse('ExamDetail', examDetailSchema),
  placement: modelOrReuse('Placement', placementSchema),
  interviewTraining: modelOrReuse('InterviewTraining', interviewTrainingSchema),
};

