-- Subset binding; full ABI in ifcore.h. Link with -lifcore.
with Interfaces;
with Ada.Text_IO;
procedure Ifcore_Demo is
   function Illca_Version return Interfaces.Unsigned_32
     with Import, Convention => C, External_Name => "illca_version";
   function Fin_Version return Interfaces.Unsigned_32
     with Import, Convention => C, External_Name => "fin_version";
   function Template_Answer return Interfaces.Integer_32
     with Import, Convention => C, External_Name => "if_template_answer";
begin
   Ada.Text_IO.Put_Line (Interfaces.Unsigned_32'Image (Illca_Version));
   Ada.Text_IO.Put_Line (Interfaces.Unsigned_32'Image (Fin_Version));
   Ada.Text_IO.Put_Line (Interfaces.Integer_32'Image (Template_Answer));
end Ifcore_Demo;
